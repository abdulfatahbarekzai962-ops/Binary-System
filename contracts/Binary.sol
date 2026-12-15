
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/*
 * BinaryTreeReward
 *
 * Development draft.
 * NOT audited or production-ready.
 *
 * Token: Standard 6-decimal TRC20
 * Registration fee: 10 USDT
 * Owner share: 4 USDT
 * Reward reserve: 6 USDT
 *
 * Features:
 * - Binary tree structure
 * - Automatic reward calculation
 * - Two independent reward queues
 * - Registration remains open during settlement
 * - Proportional reward settlement
 * - Unpaid rewards carry forward
 * - Keeper-based settlement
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

    /*
     * Queue A and Queue B
     *
     * One queue is used for the active settlement.
     * The other queue receives new rewards and unpaid balances.
     */

    bool private currentQueueIsA = true;

    address private queueAHead;
    address private queueATail;
    uint256 private queueACount;

    address private queueBHead;
    address private queueBTail;
    uint256 private queueBCount;

    mapping(address => address) private nextA;
    mapping(address => address) private nextB;

    mapping(address => bool) private queuedA;
    mapping(address => bool) private queuedB;

    mapping(address => uint256) private rewardA;
    mapping(address => uint256) private rewardB;

    uint256 public currentPendingRewards;
    uint256 public nextPendingRewards;

    /*
     * Settlement information
     */

    bool public settlementActive;

    uint256 public settlementNumerator;
    uint256 public settlementDenominator;
    uint256 public settlementRemaining;

    uint256 private lockState = 1;

    /*
     * Events
     */

    event MemberRegistered(
        address indexed member,
        address indexed parent,
        bool isLeft,
        uint256 timestamp
    );

    event OwnerSharePaid(
        address indexed owner,
        uint256 amount
    );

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

    event RewardPaid(
        address indexed member,
        uint256 amount
    );

    event SettlementFinished(
        uint256 remainingLiabilities,
        uint256 remainingRecipients
    );

    event OwnershipTransferred(
        address indexed oldOwner,
        address indexed newOwner
    );

    /*
     * Modifiers
     */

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

    /*
     * Constructor
     */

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

    /*
     * Safe token transfers
     */

    function _safeTransfer(
        address to,
        uint256 amount
    ) internal {
        (bool success, bytes memory data) =
            address(usdt).call(
                abi.encodeWithSelector(
                    IERC20Minimal.transfer.selector,
                    to,
                    amount
                )
            );

        require(
            success &&
            (
                data.length == 0 ||
                (
                    data.length == 32 &&
                    abi.decode(data, (bool))
                )
            ),
            "token transfer failed"
        );
    }

    function _safeTransferFrom(
        address from,
        address to,
        uint256 amount
    ) internal {
        (bool success, bytes memory data) =
            address(usdt).call(
                abi.encodeWithSelector(
                    IERC20Minimal.transferFrom.selector,
                    from,
                    to,
                    amount
                )
            );

        require(
            success &&
            (
                data.length == 0 ||
                (
                    data.length == 32 &&
                    abi.decode(data, (bool))
                )
            ),
            "token transferFrom failed"
        );
    }

    /*
     * Queue helpers
     */

    function _enqueueA(address member) internal {
        if (queuedA[member]) {
            return;
        }

        queuedA[member] = true;

        if (queueATail == address(0)) {
            queueAHead = member;
            queueATail = member;
        } else {
            nextA[queueATail] = member;
            queueATail = member;
        }

        queueACount++;
    }

    function _enqueueB(address member) internal {
        if (queuedB[member]) {
            return;
        }

        queuedB[member] = true;

        if (queueBTail == address(0)) {
            queueBHead = member;
            queueBTail = member;
        } else {
            nextB[queueBTail] = member;
            queueBTail = member;
        }

        queueBCount++;
    }

    function _enqueueCurrent(address member) internal {
        if (currentQueueIsA) {
            _enqueueA(member);
        } else {
            _enqueueB(member);
        }
    }

    function _enqueueNext(address member) internal {
        if (currentQueueIsA) {
            _enqueueB(member);
        } else {
            _enqueueA(member);
        }
    }

    function _addCurrentReward(
        address member,
        uint256 amount
    ) internal {
        if (currentQueueIsA) {
            rewardA[member] += amount;
        } else {
            rewardB[member] += amount;
        }

        currentPendingRewards += amount;

        _enqueueCurrent(member);
    }

    function _addNextReward(
        address member,
        uint256 amount
    ) internal {
        if (currentQueueIsA) {
            rewardB[member] += amount;
        } else {
            rewardA[member] += amount;
        }

        nextPendingRewards += amount;

        _enqueueNext(member);
    }

    function _popCurrent()
        internal
        returns (address recipient)
    {
        if (currentQueueIsA) {
            recipient = queueAHead;

            require(
                recipient != address(0),
                "empty current queue"
            );

            queueAHead = nextA[recipient];

            delete nextA[recipient];

            if (queueAHead == address(0)) {
                queueATail = address(0);
            }

            queuedA[recipient] = false;

            queueACount--;
        } else {
            recipient = queueBHead;

            require(
                recipient != address(0),
                "empty current queue"
            );

            queueBHead = nextB[recipient];

            delete nextB[recipient];

            if (queueBHead == address(0)) {
                queueBTail = address(0);
            }

            queuedB[recipient] = false;

            queueBCount--;
        }
    }

    function _getCurrentReward(
        address member
    ) internal view returns (uint256) {
        if (currentQueueIsA) {
            return rewardA[member];
        }

        return rewardB[member];
    }

    function _clearCurrentReward(address member)
        internal
    {
        if (currentQueueIsA) {
            delete rewardA[member];
        } else {
            delete rewardB[member];
        }
    }

    /*
     * Registration
     *
     * Registration is allowed even during settlement.
     */

    function register(
        address parent,
        bool isLeft
    ) external nonReentrant {
        require(
            !members[msg.sender].registered,
            "already registered"
        );

        require(
            parent != address(0),
            "invalid parent"
        );

        require(
            members[parent].registered,
            "parent not registered"
        );

        require(
            totalMembers < MAX_MEMBERS,
            "member cap reached"
        );

        if (isLeft) {
            require(
                members[parent].leftChild == address(0),
                "left occupied"
            );
        } else {
            require(
                members[parent].rightChild == address(0),
                "right occupied"
            );
        }

        uint256 beforeBalance =
            usdt.balanceOf(address(this));

        _safeTransferFrom(
            msg.sender,
            address(this),
            REGISTER_FEE
        );

        uint256 afterBalance =
            usdt.balanceOf(address(this));

        require(
            afterBalance - beforeBalance == REGISTER_FEE,
            "incorrect token amount"
        );

        _safeTransfer(owner, OWNER_SHARE);

        totalOwnerPaid += OWNER_SHARE;

        emit OwnerSharePaid(
            owner,
            OWNER_SHARE
        );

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

        emit MemberRegistered(
            msg.sender,
            parent,
            isLeft,
            block.timestamp
        );

        _updateAncestors(parent, msg.sender);
    }

    /*
     * Update ancestors
     */

    function _updateAncestors(
        address parent,
        address child
    ) internal {
        address current = parent;
        address currentChild = child;

        uint256 depth;

        while (current != address(0)) {
            require(
                depth < MAX_DEPTH,
                "maximum tree depth exceeded"
            );

            Member storage m = members[current];

            if (m.leftChild == currentChild) {
                m.leftCount++;
            } else if (m.rightChild == currentChild) {
                m.rightCount++;
            } else {
                revert("broken parent-child link");
            }

            uint256 descendants =
                m.leftCount + m.rightCount;

            while (
                m.nextRewardLevel <= MAX_REWARD_LEVEL
            ) {
                uint8 level = m.nextRewardLevel;

                uint256 threshold =
                    (2 ** (uint256(level) + 1)) - 2;

                if (descendants < threshold) {
                    break;
                }

                uint256 reward =
                    4 *
                    (2 ** (uint256(level) - 1)) *
                    1_000_000;

                _accrueReward(
                    current,
                    reward,
                    level
                );

                m.nextRewardLevel++;
            }

            currentChild = current;
            current = m.parent;

            depth++;
        }
    }

    /*
     * Accrue rewards
     */

    function _accrueReward(
        address member,
        uint256 amount,
        uint8 level
    ) internal {
        members[member].pendingReward += amount;

        totalPendingRewards += amount;

        if (settlementActive) {
            _addNextReward(member, amount);
        } else {
            _addCurrentReward(member, amount);
        }

        emit RewardAccrued(
            member,
            level,
            amount
        );
    }

    /*
     * Start settlement
     */

    function startSettlement()
        external
        nonReentrant
    {
        require(
            !settlementActive,
            "settlement already active"
        );

        require(
            currentPendingRewards > 0,
            "no current rewards"
        );

        require(
            settlementRemaining == 0,
            "previous settlement incomplete"
        );

        uint256 balance =
            usdt.balanceOf(address(this));

        require(
            balance > 0,
            "no reward balance"
        );

        uint256 numerator = balance;

        if (numerator > currentPendingRewards) {
            numerator = currentPendingRewards;
        }

        settlementNumerator = numerator;

        settlementDenominator = currentPendingRewards;

        settlementRemaining =
            currentQueueIsA
                ? queueACount
                : queueBCount;

        require(
            settlementRemaining > 0,
            "empty reward queue"
        );

        settlementActive = true;

        emit SettlementStarted(
            settlementNumerator,
            settlementDenominator,
            settlementRemaining
        );
    }

    /*
     * Process settlement
     */

    function processSettlement(
        uint256 batchSize
    ) external nonReentrant {
        require(
            settlementActive,
            "no active settlement"
        );

        require(
            batchSize > 0 &&
            batchSize <= MAX_BATCH,
            "invalid batch size"
        );

        uint256 processed;

        while (
            processed < batchSize &&
            settlementRemaining > 0
        ) {
            address recipient = _popCurrent();

            settlementRemaining--;

            processed++;

            uint256 owed =
                _getCurrentReward(recipient);

            _clearCurrentReward(recipient);

            require(
                currentPendingRewards >= owed,
                "current reward accounting error"
            );

            currentPendingRewards -= owed;

            uint256 payout =
                (owed * settlementNumerator) /
                settlementDenominator;

            uint256 remainingReward =
                owed - payout;

            if (payout > 0) {
                members[recipient].pendingReward -= payout;

                totalPendingRewards -= payout;

                totalRewardsPaid += payout;

                _safeTransfer(
                    recipient,
                    payout
                );

                emit RewardPaid(
                    recipient,
                    payout
                );
            }

            /*
             * Unpaid balance goes to next queue.
             * New rewards for this member may already
             * exist in that queue.
             */

            if (remainingReward > 0) {
                _addNextReward(
                    recipient,
                    remainingReward
                );
            }
        }

        /*
         * Finish this settlement and switch queues.
         */

        if (settlementRemaining == 0) {
            settlementActive = false;

            settlementNumerator = 0;
            settlementDenominator = 0;

            /*
             * The next queue becomes the current queue.
             */

            currentQueueIsA = !currentQueueIsA;

            currentPendingRewards = nextPendingRewards;

            nextPendingRewards = 0;

            uint256 remainingRecipients =
                currentQueueIsA
                    ? queueACount
                    : queueBCount;

            emit SettlementFinished(
                totalPendingRewards,
                remainingRecipients
            );
        }
    }

    /*
     * Ownership
     */

    function transferOwnership(
        address newOwner
    ) external onlyOwner {
        require(
            newOwner != address(0),
            "invalid owner"
        );

        address oldOwner = owner;

        owner = newOwner;

        emit OwnershipTransferred(
            oldOwner,
            newOwner
        );
    }

    /*
     * Member information
     */

    function getMemberInfo(
        address member
    )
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

    /*
     * Queue information
     */

    function queueHead()
        public
        view
        returns (address)
    {
        return currentQueueIsA
            ? queueAHead
            : queueBHead;
    }

    function queueTail()
        public
        view
        returns (address)
    {
        return currentQueueIsA
            ? queueATail
            : queueBTail;
    }

    function pendingQueueCount()
        public
        view
        returns (uint256)
    {
        return currentQueueIsA
            ? queueACount
            : queueBCount;
    }

    function isQueued(
        address member
    ) public view returns (bool) {
        return currentQueueIsA
            ? queuedA[member]
            : queuedB[member];
    }

    function getNextRecipient(
        address member
    ) external view returns (address) {
        return currentQueueIsA
            ? nextA[member]
            : nextB[member];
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
        return (
            queueHead(),
            queueTail(),
            pendingQueueCount()
        );
    }

    function getNextQueueStatus()
        external
        view
        returns (
            address head,
            address tail,
            uint256 count
        )
    {
        if (currentQueueIsA) {
            return (
                queueBHead,
                queueBTail,
                queueBCount
            );
        }

        return (
            queueAHead,
            queueATail,
            queueACount
        );
    }

    /*
     * Settlement information
     */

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

    function getRewardQueueTotals()
        external
        view
        returns (
            uint256 currentRewards,
            uint256 nextRewards,
            uint256 allPendingRewards
        )
    {
        return (
            currentPendingRewards,
            nextPendingRewards,
            totalPendingRewards
        );
    }

    /*
     * General information
     */

    function getRoot()
        external
        view
        returns (address)
    {
        return root;
    }

    function getTotalMembers()
        external
        view
        returns (uint256)
    {
        return totalMembers;
    }

    function getContractBalance()
        external
        view
        returns (uint256)
    {
        return usdt.balanceOf(address(this));
    }

    function getTotalPendingRewards()
        external
        view
        returns (uint256)
    {
        return totalPendingRewards;
    }

    function getTotalRewardsPaid()
        external
        view
        returns (uint256)
    {
        return totalRewardsPaid;
    }

    function getTotalOwnerPaid()
        external
        view
        returns (uint256)
    {
        return totalOwnerPaid;
    }

    function getRegisterFee()
        external
        pure
        returns (uint256)
    {
        return REGISTER_FEE;
    }

    function getOwnerShare()
        external
        pure
        returns (uint256)
    {
        return OWNER_SHARE;
    }

    function getOwner()
        external
        view
        returns (address)
    {
        return owner;
    }

    function getUSDT()
        external
        view
        returns (address)
    {
        return address(usdt);
    }
}
