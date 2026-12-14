// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/*
 * BinaryTreeReward
 *
 * Development draft. Not audited or production-ready.
 * Assumes a standard 6-decimal TRC20 token such as USDT.
 * Registration: 10 USDT.
 * Owner share: 4 USDT.
 * Reward reserve: 6 USDT.
 * Reward thresholds: 2, 6, 14, 30, 62, ...
 * Reward amounts: 4, 8, 16, 32, 64, ...
 * Deployer is root and first member.
 * Direct sponsor is also the direct parent in the binary tree.
 * Each parent has one left and one right child.
 * A keeper processes reward settlements automatically.
 */

interface IERC20Minimal {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

contract BinaryTreeReward {
    IERC20Minimal public immutable usdt;
    address public owner;
    address public immutable root;

    uint256 public constant REGISTER_FEE = 10_000_000;
    uint256 public constant OWNER_SHARE = 4_000_000;
    uint256 public constant MAX_MEMBERS = 50_000;
    uint256 public constant MAX_DEPTH = 64;
    uint256 public constant MAX_BATCH = 20;
    uint8 public constant MAX_REWARD_LEVEL = 14;

    struct Member {
        address parent;
        address leftChild;
        address rightChild;
        uint256 leftCount;
        uint256 rightCount;
        uint256 registerTime;
        uint256 pendingReward;
        uint8 nextRewardLevel;
        bool isLeft;
        bool registered;
    }

    mapping(address => Member) public members;

    uint256 public totalMembers;
    uint256 public totalOwnerPaid;
    uint256 public totalRewardsPaid;
    uint256 public totalPendingRewards;

    mapping(address => address) private nextRecipient;
    mapping(address => bool) public isQueued;
    address public queueHead;
    address public queueTail;
    uint256 public pendingQueueCount;

    bool public settlementActive;
    uint256 public settlementNumerator;
    uint256 public settlementDenominator;
    uint256 public settlementRemaining;

    uint256 private lockState = 1;

    event MemberRegistered(
        address indexed member,
        address indexed parent,
        bool isLeft,
        uint256 timestamp
    );

    event OwnerSharePaid(address indexed owner, uint256 amount);

    event RewardAccrued(
        address indexed member,
        uint8 indexed level,
        uint256 amount
    );

    event SettlementStarted(
        uint256 numerator,
        uint256 denominator,
        uint256 recipients
    );

    event RewardPaid(address indexed member, uint256 amount);

    event SettlementFinished(
        uint256 remainingLiabilities,
        uint256 remainingRecipients
    );

    event OwnershipTransferred(address indexed oldOwner, address indexed newOwner);

    modifier onlyOwner() {
        require(msg.sender == owner, "only owner");
        _;
    }

    modifier nonReentrant() {
        require(lockState == 1, "reentrant call");
        lockState = 2;
        _;
        lockState = 1;
    }

    constructor(address tokenAddress) {
        require(tokenAddress != address(0), "invalid token");

        usdt = IERC20Minimal(tokenAddress);
        owner = msg.sender;
        root = msg.sender;

        Member storage first = members[msg.sender];
        first.registerTime = block.timestamp;
        first.nextRewardLevel = 1;
        first.registered = true;

        totalMembers = 1;
    }

    // Safe TRC20 transfers

    function _safeTransfer(address to, uint256 amount) internal {
        (bool success, bytes memory data) = address(usdt).call(
            abi.encodeWithSelector(IERC20Minimal.transfer.selector, to, amount)
        );

        require(
            success && (
                data.length == 0 ||
                (data.length == 32 && abi.decode(data, (bool)))
            ),
            "token transfer failed"
        );
    }

    function _safeTransferFrom(address from, address to, uint256 amount) internal {
        (bool success, bytes memory data) = address(usdt).call(
            abi.encodeWithSelector(
                IERC20Minimal.transferFrom.selector,
                from,
                to,
                amount
            )
        );

        require(
            success && (
                data.length == 0 ||
                (data.length == 32 && abi.decode(data, (bool)))
            ),
            "token transferFrom failed"
        );
    }

    // Registration

    function register(address parent, bool isLeft) external nonReentrant {
        require(!settlementActive, "settlement in progress");
        require(!members[msg.sender].registered, "already registered");
        require(parent != address(0), "invalid parent");
        require(members[parent].registered, "parent not registered");
        require(totalMembers < MAX_MEMBERS, "member cap reached");

        if (isLeft) {
            require(members[parent].leftChild == address(0), "left occupied");
        } else {
            require(members[parent].rightChild == address(0), "right occupied");
        }

        uint256 beforeBalance = usdt.balanceOf(address(this));
        _safeTransferFrom(msg.sender, address(this), REGISTER_FEE);
        uint256 afterBalance = usdt.balanceOf(address(this));

        require(
            afterBalance - beforeBalance == REGISTER_FEE,
            "incorrect token amount"
        );

        _safeTransfer(owner, OWNER_SHARE);
        totalOwnerPaid += OWNER_SHARE;

        emit OwnerSharePaid(owner, OWNER_SHARE);

        Member storage m = members[msg.sender];

        m.parent = parent;
        m.isLeft = isLeft;
        m.registerTime = block.timestamp;
        m.nextRewardLevel = 1;
        m.registered = true;

        if (isLeft) {
            members[parent].leftChild = msg.sender;
        } else {
            members[parent].rightChild = msg.sender;
        }

        totalMembers++;

        emit MemberRegistered(msg.sender, parent, isLeft, block.timestamp);

        _updateAncestors(parent, msg.sender);
    }

    // Update all ancestors

    function _updateAncestors(address parent, address child) internal {
        address current = parent;
        address currentChild = child;
        uint256 depth;

        while (current != address(0)) {
            require(depth < MAX_DEPTH, "maximum tree depth exceeded");

            Member storage m = members[current];

            if (m.leftChild == currentChild) {
                m.leftCount++;
            } else if (m.rightChild == currentChild) {
                m.rightCount++;
            } else {
                revert("broken parent-child link");
            }

            uint256 descendants = m.leftCount + m.rightCount;

            while (m.nextRewardLevel <= MAX_REWARD_LEVEL) {
                uint8 level = m.nextRewardLevel;

                uint256 threshold =
                    (2 ** (uint256(level) + 1)) - 2;

                if (descendants < threshold) {
                    break;
                }

                uint256 reward =
                    4 * (2 ** (uint256(level) - 1)) * 1_000_000;

                _accrueReward(current, reward, level);
                m.nextRewardLevel++;
            }

            currentChild = current;
            current = m.parent;
            depth++;
        }
    }

    // Add reward liability

    function _accrueReward(
        address member,
        uint256 amount,
        uint8 level
    ) internal {
        members[member].pendingReward += amount;
        totalPendingRewards += amount;

        _enqueue(member);

        emit RewardAccrued(member, level, amount);
    }

    // Reward queue

    function _enqueue(address member) internal {
        if (isQueued[member]) {
            return;
        }

        isQueued[member] = true;

        if (queueTail == address(0)) {
            queueHead = member;
            queueTail = member;
        } else {
            nextRecipient[queueTail] = member;
            queueTail = member;
        }

        pendingQueueCount++;
    }

    function getNextRecipient(address member)
        external
        view
        returns (address)
    {
        return nextRecipient[member];
    }

    // Start proportional settlement

    function startSettlement() external {
        require(!settlementActive, "settlement already active");
        require(totalPendingRewards > 0, "no pending rewards");
        require(pendingQueueCount > 0, "empty reward queue");

        uint256 balance = usdt.balanceOf(address(this));
        require(balance > 0, "no reward balance");

        uint256 numerator = balance;

        if (numerator > totalPendingRewards) {
            numerator = totalPendingRewards;
        }

        settlementNumerator = numerator;
        settlementDenominator = totalPendingRewards;
        settlementRemaining = pendingQueueCount;
        settlementActive = true;

        emit SettlementStarted(
            numerator,
            totalPendingRewards,
            pendingQueueCount
        );
    }

    // Process up to 20 recipients

    function processSettlement(uint256 batchSize)
        external
        nonReentrant
    {
        require(settlementActive, "no active settlement");
        require(
            batchSize > 0 && batchSize <= MAX_BATCH,
            "invalid batch size"
        );

        uint256 processed;

        while (
            processed < batchSize &&
            settlementRemaining > 0
        ) {
            address recipient = queueHead;
            require(recipient != address(0), "queue corrupted");

            queueHead = nextRecipient[recipient];
            delete nextRecipient[recipient];

            if (queueHead == address(0)) {
                queueTail = address(0);
            }

            pendingQueueCount--;
            settlementRemaining--;
            processed++;

            isQueued[recipient] = false;

            uint256 owed = members[recipient].pendingReward;

            uint256 payout =
                (owed * settlementNumerator) /
                settlementDenominator;

            if (payout > 0) {
                members[recipient].pendingReward = owed - payout;
                totalPendingRewards -= payout;
                totalRewardsPaid += payout;

                _safeTransfer(recipient, payout);

                emit RewardPaid(recipient, payout);
            }

            if (members[recipient].pendingReward > 0) {
                _enqueue(recipient);
            } else {
                isQueued[recipient] = false;
            }
        }

        if (settlementRemaining == 0) {
            settlementActive = false;

            settlementNumerator = 0;
            settlementDenominator = 0;

            emit SettlementFinished(
                totalPendingRewards,
                pendingQueueCount
            );
        }
    }

    // Ownership

    function transferOwnership(address newOwner)
        external
        onlyOwner
    {
        require(newOwner != address(0), "invalid owner");

        address oldOwner = owner;
        owner = newOwner;

        emit OwnershipTransferred(oldOwner, newOwner);
    }

    // Member information

    function getMemberInfo(address member)
        external
        view
        returns (
            address wallet,
            address parent,
            address leftChild,
            address rightChild,
            uint256 leftCount,
            uint256 rightCount,
            uint256 registerTime,
            uint256 pendingReward,
            uint8 nextRewardLevel,
            bool isLeft,
            bool registered
        )
    {
        Member memory m = members[member];

        return (
            member,
            m.parent,
            m.leftChild,
            m.rightChild,
            m.leftCount,
            m.rightCount,
            m.registerTime,
            m.pendingReward,
            m.nextRewardLevel,
            m.isLeft,
            m.registered
        );
    }

    function getRoot() external view returns (address) {
        return root;
    }

    function getTotalMembers() external view returns (uint256) {
        return totalMembers;
    }

    function getContractBalance() external view returns (uint256) {
        return usdt.balanceOf(address(this));
    }

    function getTotalPendingRewards() external view returns (uint256) {
        return totalPendingRewards;
    }

    function getTotalRewardsPaid() external view returns (uint256) {
        return totalRewardsPaid;
    }

    function getTotalOwnerPaid() external view returns (uint256) {
        return totalOwnerPaid;
    }

    function getQueueStatus()
        external
        view
        returns (
            address head,
            address tail,
            uint256 count
        )
    {
        return (queueHead, queueTail, pendingQueueCount);
    }

    function getSettlementStatus()
        external
        view
        returns (
            bool active,
            uint256 remaining,
            uint256 numerator,
            uint256 denominator
        )
    {
        return (
            settlementActive,
            settlementRemaining,
            settlementNumerator,
            settlementDenominator
        );
    }

    function getRegisterFee() external pure returns (uint256) {
        return REGISTER_FEE;
    }

    function getOwnerShare() external pure returns (uint256) {
        return OWNER_SHARE;
    }

    function getOwner() external view returns (address) {
        return owner;
    }

    function getUSDT() external view returns (address) {
        return address(usdt);
    }
}
