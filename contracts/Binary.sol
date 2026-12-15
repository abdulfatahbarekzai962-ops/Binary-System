// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/*
 * BinaryTreeReward
 *
 * Development version.
 * NOT audited. Do not use with real funds before
 * independent security and economic testing.
 *
 * Token: Standard 6-decimal TRC20
 * Registration fee: 10 USDT
 * Owner share: 4 USDT
 * Reward reserve: 6 USDT
 *
 * Features:
 * - Binary tree structure
 * - Balanced left/right reward calculation
 * - Each reward level paid only once
 * - Immediate reward payments
 * - No reward queues
 * - No unpaid reward liabilities
 * - Registration reverts if all triggered rewards
 *   cannot be paid immediately
 */

interface IERC20Minimal {
    function transfer(
        address to,
        uint256 amount
    ) external returns (bool);

    function transferFrom(
        address from,
        address to,
        uint256 amount
    ) external returns (bool);

    function balanceOf(
        address account
    ) external view returns (uint256);
}

contract BinaryTreeReward {

    IERC20Minimal public immutable usdt;

    address public owner;
    address public immutable root;

    uint256 public constant REGISTER_FEE = 10_000_000;
    uint256 public constant OWNER_SHARE = 4_000_000;

    uint256 public constant MAX_MEMBERS = 50_000;
    uint256 public constant MAX_DEPTH = 64;

    uint8 public constant MAX_REWARD_LEVEL = 14;

    struct Member {
        address parent;
        address leftChild;
        address rightChild;

        uint256 leftCount;
        uint256 rightCount;

        uint256 registerTime;
        uint256 totalRewardPaid;

        uint8 nextRewardLevel;
        bool isLeft;
        bool registered;
    }

    mapping(address => Member) public members;

    uint256 public totalMembers;
    uint256 public totalOwnerPaid;
    uint256 public totalRewardsPaid;

    uint256 private lockState = 1;

    // Events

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

    event RewardPaid(
        address indexed member,
        uint8 indexed level,
        uint256 amount
    );

    event OwnershipTransferred(
        address indexed oldOwner,
        address indexed newOwner
    );

    // Modifiers

    modifier onlyOwner() {
        require(
            msg.sender == owner,
            "only owner"
        );
        _;
    }

    modifier nonReentrant() {
        require(
            lockState == 1,
            "reentrant call"
        );

        lockState = 2;
        _;

        lockState = 1;
    }

    // Constructor

    constructor(address tokenAddress) {
        require(
            tokenAddress != address(0),
            "invalid token"
        );

        require(
            tokenAddress.code.length > 0,
            "token is not a contract"
        );

        usdt = IERC20Minimal(tokenAddress);

        owner = msg.sender;
        root = msg.sender;

        Member storage first = members[msg.sender];

        first.registerTime = block.timestamp;
        first.nextRewardLevel = 1;
        first.registered = true;

        totalMembers = 1;
    }

    // Safe token transfer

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

    // Registration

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
            afterBalance >= beforeBalance &&
            afterBalance - beforeBalance == REGISTER_FEE,
            "incorrect token amount"
        );

        // Pay owner immediately.

        _safeTransfer(
            owner,
            OWNER_SHARE
        );

        totalOwnerPaid += OWNER_SHARE;

        emit OwnerSharePaid(
            owner,
            OWNER_SHARE
        );

        // Register new member.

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

        // Update all ancestors and pay rewards.

        _updateAncestors(
            parent,
            msg.sender
        );
    }

    // Update ancestor counts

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

            uint256 balancedCount =
                m.leftCount < m.rightCount
                    ? m.leftCount
                    : m.rightCount;

            // Pay every newly completed level.

            while (
                m.nextRewardLevel <= MAX_REWARD_LEVEL
            ) {

                uint8 level = m.nextRewardLevel;

                uint256 threshold =
                    (2 ** uint256(level)) - 1;

                if (balancedCount < threshold) {
                    break;
                }

                uint256 reward =
                    4 *
                    (2 ** (uint256(level) - 1)) *
                    1_000_000;

                _payReward(
                    current,
                    level,
                    reward
                );

                m.nextRewardLevel++;
            }

            currentChild = current;
            current = m.parent;

            depth++;
        }
    }

    // Immediate reward payment

    function _payReward(
        address member,
        uint8 level,
        uint256 amount
    ) internal {

        uint256 balance =
            usdt.balanceOf(address(this));

        // Never create unpaid reward debt.

        require(
            balance >= amount,
            "insufficient reward reserve"
        );

        _safeTransfer(
            member,
            amount
        );

        members[member].totalRewardPaid += amount;

        totalRewardsPaid += amount;

        emit RewardPaid(
            member,
            level,
            amount
        );
    }

    // Ownership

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

    // Member information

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
            uint256 totalRewardPaid,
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
            m.totalRewardPaid,
            m.nextRewardLevel,
            m.isLeft,
            m.registered
        );
    }

    // General information

    function getRoot()
        external
        view
        returns (address)
    {
        return root;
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
}
