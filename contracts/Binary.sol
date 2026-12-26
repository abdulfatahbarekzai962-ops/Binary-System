// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 value) external returns (bool);
    function transferFrom(address from, address to, uint256 value) external returns (bool);
    function allowance(address owner, address spender) external view returns (uint256);
    function approve(address spender, uint256 value) external returns (bool);
}

contract BscRewardTree {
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

    IERC20 public immutable usdt;
    address public owner;
    address public root;

    uint256 public totalMembers;
    uint256 public totalRewardsPaid;
    uint256 public totalOwnerPaid;

    uint256 public constant REGISTER_FEE = 100 * 1e18; // مثال: 100 USDT با 18 اعشار در BSC
    uint256 public constant OWNER_SHARE = 10 * 1e18;   // مثال: 10 USDT سهم مالک

    mapping(address => Member) private members;

    event RewardPaid(address indexed member, uint8 level, uint256 amount);
    event OwnershipTransferred(address indexed oldOwner, address indexed newOwner);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    constructor(address _usdt, address _root) {
        require(_usdt != address(0), "invalid usdt address");
        require(_root != address(0), "invalid root address");

        usdt = IERC20(_usdt);
        owner = msg.sender;
        root = _root;

        members[_root].registered = true;
        members[_root].registerTime = block.timestamp;
        totalMembers = 1;
    }

    // Reward distribution

    function _payReward(
        address member,
        uint8 level,
        uint256 amount
    ) internal {
        require(member != address(0), "invalid member");
        require(members[member].registered, "member not registered");
        require(amount > 0, "zero amount");

        uint256 balance = usdt.balanceOf(address(this));

        // Never create unpaid reward debt.
        require(balance >= amount, "insufficient reward reserve");

        // Checks-Effects-Interactions: update state before external token transfer
        members[member].totalRewardPaid += amount;
        totalRewardsPaid += amount;

        _safeTransfer(member, amount);

        emit RewardPaid(member, level, amount);
    }

    function _safeTransfer(address to, uint256 value) internal {
        require(to != address(0), "invalid recipient");
        require(address(usdt).code.length > 0, "token contract not found");

        (bool success, bytes memory data) = address(usdt).call(
            abi.encodeWithSelector(IERC20.transfer.selector, to, value)
        );

        require(
            success && (data.length == 0 || abi.decode(data, (bool))),
            "safe transfer failed"
        );
    }

    // Ownership

    function transferOwnership(
        address newOwner
    ) external onlyOwner {
        require(newOwner != address(0), "invalid owner");

        address oldOwner = owner;
        owner = newOwner;

        emit OwnershipTransferred(oldOwner, newOwner);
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

    function getRoot() external view returns (address) {
        return root;
    }

    function getOwner() external view returns (address) {
        return owner;
    }

    function getUSDT() external view returns (address) {
        return address(usdt);
    }

    function getTotalMembers() external view returns (uint256) {
        return totalMembers;
    }

    function getContractBalance() external view returns (uint256) {
        return usdt.balanceOf(address(this));
    }

    function getTotalRewardsPaid() external view returns (uint256) {
        return totalRewardsPaid;
    }

    function getTotalOwnerPaid() external view returns (uint256) {
        return totalOwnerPaid;
    }

    function getRegisterFee() external pure returns (uint256) {
        return REGISTER_FEE;
    }

    function getOwnerShare() external pure returns (uint256) {
        return OWNER_SHARE;
    }
}
