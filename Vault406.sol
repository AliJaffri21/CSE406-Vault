// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address recipient, uint256 amount) external returns (bool);
    function allowance(address owner, address spender) external view returns (uint256);
    function approve(address spender, uint256 amount) external returns (bool);
    function transferFrom(address sender, address recipient, uint256 amount) external returns (bool);

    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Approval(address indexed owner, address indexed spender, uint256 amount);
}

contract Vault {

    IERC20 public immutable token;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;

    address public admin;
    uint256 public feePercent = 200;

    uint256 private _nextMembershipTokenId;
    mapping(uint256 => address) public ownerOfMembershipToken;
    mapping(address => uint256) public membershipBalanceOf;
    mapping(address => uint256) public membershipTokenOf;

    event Deposit(address indexed user, uint256 assets, uint256 shares);
    event Withdraw(address indexed user, uint256 shares, uint256 netAssets, uint256 fee);
    event MembershipMinted(address indexed to, uint256 tokenId);
    event MembershipRevoked(address indexed from, uint256 tokenId);

    constructor(address _token, address _admin) {
        token = IERC20(_token);
        admin = _admin;
    }

    function _mintMembership(address to) internal {
        if (membershipBalanceOf[to] > 0) {
            return;
        }

        uint256 tokenId = _nextMembershipTokenId;
        _nextMembershipTokenId++;

        ownerOfMembershipToken[tokenId] = to;
        membershipBalanceOf[to] = 1;
        membershipTokenOf[to] = tokenId;

        emit MembershipMinted(to, tokenId);
    }

    function _revokeMembership(address from) internal {
        if (membershipBalanceOf[from] == 0) {
            return;
        }

        uint256 tokenId = membershipTokenOf[from];

        ownerOfMembershipToken[tokenId] = address(0);
        membershipBalanceOf[from] = 0;
        membershipTokenOf[from] = 0;

        emit MembershipRevoked(from, tokenId);
    }

    function _mint(address _to, uint256 _shares) private {
        totalSupply += _shares;
        balanceOf[_to] += _shares;
        _mintMembership(_to);
    }

    function _burn(address _from, uint256 _shares) private {
        totalSupply -= _shares;
        balanceOf[_from] -= _shares;
    }

    function deposit(uint256 _amount) external {
        require(_amount > 0, "Vault: deposit amount must be > 0");

        uint256 shares;
        if (totalSupply == 0) {
            shares = _amount;
        } else {
            shares = (_amount * totalSupply) / token.balanceOf(address(this));
        }

        _mint(msg.sender, shares);
        token.transferFrom(msg.sender, address(this), _amount);

        emit Deposit(msg.sender, _amount, shares);
    }

    function withdraw(uint256 _shares) external {
        require(_shares > 0, "Vault: shares must be > 0");
        require(balanceOf[msg.sender] >= _shares, "Vault: insufficient shares");

        uint256 grossAmount = (_shares * token.balanceOf(address(this))) / totalSupply;

        _burn(msg.sender, _shares);

        uint256 fee = (grossAmount * feePercent) / 10_000;
        uint256 amount = grossAmount - fee;

        token.transfer(msg.sender, amount);
        token.transfer(admin, fee);

        emit Withdraw(msg.sender, _shares, amount, fee);

        if (balanceOf[msg.sender] == 0) {
            _revokeMembership(msg.sender);
        }
    }

    function setFeePercent(uint256 _newFeePercent) external {
        require(msg.sender == admin, "Vault: caller is not admin");
        require(_newFeePercent <= 1000, "Vault: fee too high");
        feePercent = _newFeePercent;
    }

    function transferAdmin(address _newAdmin) external {
        require(msg.sender == admin, "Vault: caller is not admin");
        require(_newAdmin != address(0), "Vault: zero address");
        admin = _newAdmin;
    }

    function sharesToAssets(uint256 _shares) external view returns (uint256) {
        if (totalSupply == 0) return 0;
        return (_shares * token.balanceOf(address(this))) / totalSupply;
    }

    function assetsToShares(uint256 _assets) external view returns (uint256) {
        if (totalSupply == 0) return _assets;
        return (_assets * totalSupply) / token.balanceOf(address(this));
    }

    function isMember(address _user) external view returns (bool) {
        return membershipBalanceOf[_user] > 0;
    }

    function totalAssets() external view returns (uint256) {
        return token.balanceOf(address(this));
    }
}
