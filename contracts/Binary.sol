// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 value) external returns (bool);
    function transferFrom(address from, address to, uint256 value) external returns (bool);
    function allowance(address owner, address spender) external view returns (uint256);
    function decimals() external view returns (uint8);
    function approve(address spender, uint256 value) external returns (bool);
}

contract BscBinaryRewardTreeFinal {
    struct Member {
        address referrer;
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

    // BSC USDT uses 18 decimals (1e18)
    uint256 public constant REGISTER_FEE = 10 * 1e18;
    uint256 public constant OWNER_SHARE = 3 * 1e18;
    uint8 public constant MAX_REWARD_LEVELS = 5;
    uint16 public constant MAX_ANCESTOR_HOPS = 64;

    // Level reward distribution (sum = 90 USDT out of 100 USDT fee)
    uint256[5] public levelRewards = [
        2333333333333333333, // Level 1
        1555555555555555555, // Level 2
        1166666666666666666, // Level 3
        1166666666666666666, // Level 4
        777777777777777780  // Level 5
    ];

    mapping(address => Member) private members;

    event MemberRegistered(
        address indexed member,
        address indexed referrer,
        address indexed parent,
        bool isLeft,
        uint256 registerTime
    );
    event OwnerSharePaid(address indexed owner, uint256 amount);
    event RewardPaid(address indexed member, uint8 level, uint256 amount);
    event OwnershipTransferred(address indexed oldOwner, address indexed newOwner);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    constructor(address _usdt, address _root) {
        require(_usdt != address(0), "invalid usdt address");
        require(_root != address(0), "invalid root address");
        require(REGISTER_FEE >= OWNER_SHARE, "invalid fee configuration");
        require(IERC20(_usdt).decimals() == 18, "USDT must use 18 decimals");

        uint256 totalLevelRewards = 0;
        for (uint256 i = 0; i < MAX_REWARD_LEVELS; i++) {
            totalLevelRewards += levelRewards[i];
        }
        require(OWNER_SHARE + totalLevelRewards == REGISTER_FEE, "fee distribution mismatch");

        usdt = IERC20(_usdt);
        owner = msg.sender;
        root = _root;

        members[_root].registered = true;
        members[_root].registerTime = block.timestamp;
        totalMembers = 1;
    }

    // =============================================================
    // Registration & Bounded Upline Updates (Predictable Gas)
    // =============================================================

    function register(
        address referrer,
        address placementParent,
        bool placeLeft
    ) external {
        address newMember = msg.sender;

        require(newMember != address(0), "invalid member");
        require(!members[newMember].registered, "already registered");
        require(referrer != address(0) && members[referrer].registered, "invalid referrer");
        require(newMember != referrer, "cannot self-refer");
        require(
            placementParent != address(0) && members[placementParent].registered,
            "invalid placement parent"
        );
        require(
            _isWithinBoundedSubtree(placementParent, referrer, MAX_ANCESTOR_HOPS),
            "placement outside allowed subtree"
        );

        if (placeLeft) {
            require(members[placementParent].leftChild == address(0), "left slot occupied");
        } else {
            require(members[placementParent].rightChild == address(0), "right slot occupied");
        }

        // 1. Collect registration fee from caller
        _safeTransferFrom(msg.sender, address(this), REGISTER_FEE);

        // 2. Store new member and attach to target slot
        Member storage m = members[newMember];
        m.referrer = referrer;
        m.parent = placementParent;
        m.registerTime = block.timestamp;
        m.isLeft = placeLeft;
        m.registered = true;

        if (placeLeft) {
            members[placementParent].leftChild = newMember;
        } else {
            members[placementParent].rightChild = newMember;
        }

        totalMembers += 1;

        // 3. Update ancestor left/right counters with fixed upper bound
        _updateUplineCountsBounded(placementParent, placeLeft, MAX_ANCESTOR_HOPS);

        emit MemberRegistered(
            newMember,
            referrer,
            placementParent,
            placeLeft,
            block.timestamp
        );

        // 4. Pay owner share using CEI
        if (OWNER_SHARE > 0) {
            uint256 balance = usdt.balanceOf(address(this));
            if (balance >= OWNER_SHARE) {
                totalOwnerPaid += OWNER_SHARE;
                _safeTransfer(owner, OWNER_SHARE);
                emit OwnerSharePaid(owner, OWNER_SHARE);
            }
        }

        // 5. Pay upline rewards across fixed levels
        _distributeUplineRewards(referrer);
    }

    function _isWithinBoundedSubtree(
        address candidate,
        address ancestor,
        uint16 maxHops
    ) internal view returns (bool) {
        if (candidate == ancestor) {
            return true;
        }

        address current = members[candidate].parent;
        for (uint16 i = 0; i < maxHops && current != address(0); i++) {
            if (current == ancestor) {
                return true;
            }
            current = members[current].parent;
        }

        return false;
    }

    function _updateUplineCountsBounded(
        address directParent,
        bool placedOnLeft,
        uint16 maxHops
    ) internal {
        address current = directParent;
        bool currentSideIsLeft = placedOnLeft;

        for (uint16 i = 0; i < maxHops && current != address(0); i++) {
            if (currentSideIsLeft) {
                members[current].leftCount += 1;
            } else {
                members[current].rightCount += 1;
            }

            address nextParent = members[current].parent;
            if (nextParent == address(0)) {
                break;
            }
            currentSideIsLeft = members[current].isLeft;
            current = nextParent;
        }
    }

    // =============================================================
    // Reward Distribution & Safe ERC20 Transfers
    // =============================================================

    function _distributeUplineRewards(address startReferrer) internal {
        address current = startReferrer;

        for (uint8 level = 1; level <= MAX_REWARD_LEVELS; level++) {
            if (current == address(0)) {
                break;
            }

            uint256 rewardAmount = levelRewards[level - 1];
            if (rewardAmount > 0 && members[current].registered) {
                _payReward(current, level, rewardAmount);
            }

            current = members[current].referrer;
        }
    }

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
        members[member].nextRewardLevel = level < MAX_REWARD_LEVELS ? level + 1 : MAX_REWARD_LEVELS;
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
            success && (data.length == 0 || (data.length == 32 && abi.decode(data, (bool)))),
            "safe transfer failed"
        );
    }

    function _safeTransferFrom(address from, address to, uint256 value) internal {
        require(from != address(0) && to != address(0), "invalid address");
        require(address(usdt).code.length > 0, "token contract not found");

        (bool success, bytes memory data) = address(usdt).call(
            abi.encodeWithSelector(IERC20.transferFrom.selector, from, to, value)
        );

        require(
            success && (data.length == 0 || (data.length == 32 && abi.decode(data, (bool)))),
            "safe transferFrom failed"
        );
    }

    // =============================================================
    // Ownership
    // =============================================================

    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "invalid owner");

        address oldOwner = owner;
        owner = newOwner;

        emit OwnershipTransferred(oldOwner, newOwner);
    }

    // =============================================================
    // Member & General Information
    // =============================================================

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

    function getReferrer(address member) external view returns (address) {
        return members[member].referrer;
    }

    function getLevelReward(uint8 level) external view returns (uint256) {
        require(level >= 1 && level <= MAX_REWARD_LEVELS, "invalid level");
        return levelRewards[level - 1];
    }

    function getMaxAncestorHops() external pure returns (uint16) {
        return MAX_ANCESTOR_HOPS;
    }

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
