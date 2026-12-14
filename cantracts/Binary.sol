// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

interface ITRC20 {
    function transferFrom(address from, address to, uint256 value) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 value) external returns (bool);
}

contract BinarySystemDirect {
    // آدرس USDT به فرمت عددی (دسیمال) برای جلوگیری از خطای Checksum
    ITRC20 public constant usdt = ITRC20(address(1168356982889171770425187314158677174924016182076));
    
    address public owner;

    // ساختار اطلاعات هر کاربر
    struct User {
        address walletAddress; // آدرس کیف پول کاربر
        address parent;        // آدرس والد (بالاسری)
        address leftChild;     // جایگاه چپ
        address rightChild;    // جایگاه راست
        uint256 leftCount;     // تعداد افراد شاخه چپ
        uint256 rightCount;    // تعداد افراد شاخه راست
        bool rewardPaid;       // آیا پاداش تعادل پرداخت شده است؟
    }

    // نگاشت اطلاعات کاربران
    mapping(address => User) public users;
    // نگاشت وضعیت ثبت‌نام
    mapping(address => bool) public isRegistered;
    
    // لیست کاربرانی که به تعادل رسیده‌اند (برای مشاهده مالک)
    address[] public pendingRewards;

    // رویدادها
    event Registered(address indexed user, address indexed parent, uint8 position);
    event RewardReady(address indexed user, address indexed parent, uint256 amount);

    constructor() {
        owner = msg.sender;
        users[owner].walletAddress = owner;
        isRegistered[owner] = true;
    }

    // ==========================================
    // تابع ثبت‌نام
    // ==========================================
    function register(address _parent, uint8 _position) external {
        require(!isRegistered[msg.sender], "Already registered");
        require(isRegistered[_parent], "Parent not registered");
        require(_position == 0 || _position == 1, "Invalid position (0=Left, 1=Right)");

        // انتقال ۱۰ USDT به مالک
        require(usdt.transferFrom(msg.sender, owner, 10 * 10**6), "Payment failed");

        users[msg.sender].walletAddress = msg.sender;
        users[msg.sender].parent = _parent;
        isRegistered[msg.sender] = true;

        if (_position == 0) {
            require(users[_parent].leftChild == address(0), "Left occupied");
            users[_parent].leftChild = msg.sender;
            users[_parent].leftCount++;
        } else {
            require(users[_parent].rightChild == address(0), "Right occupied");
            users[_parent].rightChild = msg.sender;
            users[_parent].rightCount++;
        }

        emit Registered(msg.sender, _parent, _position);
        checkBalance(_parent);
    }

    // ==========================================
    // بررسی تعادل
    // ==========================================
    function checkBalance(address _user) internal {
        if (users[_user].leftCount == users[_user].rightCount && !users[_user].rewardPaid) {
            users[_user].rewardPaid = true;
            pendingRewards.push(_user);
            emit RewardReady(_user, users[_user].parent, 2 * 10**6);
        }
    }

    // ==========================================
    // توابع خواندنی (Read Contract)
    // ==========================================
    function getPendingRewards() external view returns (address[] memory) {
        return pendingRewards;
    }

    function getUserInfo(address _user) external view returns (
        address parent, 
        address left, 
        address right, 
        uint256 leftCount, 
        uint256 rightCount, 
        bool rewardPaid
    ) {
        User memory u = users[_user];
        return (u.parent, u.leftChild, u.rightChild, u.leftCount, u.rightCount, u.rewardPaid);
    }

    // ==========================================
    // توابع مدیریتی (Write Contract)
    // ==========================================
    function clearPendingRewards() external {
        require(msg.sender == owner, "Only owner");
        delete pendingRewards;
    }

    function withdrawUSDT(uint256 _amount) external {
        require(msg.sender == owner, "Only owner");
        require(usdt.transfer(owner, _amount), "Withdraw failed");
    }
}
