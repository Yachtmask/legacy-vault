// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title LegacyVault
/// @notice A dead man's switch for native QMS. Lock funds, name a beneficiary, and keep
///         checking in. If you stop checking in for longer than your chosen interval,
///         the beneficiary can claim everything. Funds belong to the owner until then.
/// @dev No admin, no upgrades, no fees. Every vault is fully controlled by its owner.
contract LegacyVault {
    struct Vault {
        address owner;
        address beneficiary;
        uint64 interval;     // seconds the owner may stay silent
        uint64 lastCheckIn;  // timestamp of the last owner action
        bool claimed;
        uint256 balance;
    }

    uint64 public constant MIN_INTERVAL = 1 minutes;   // short on purpose so testnet demos are easy
    uint64 public constant MAX_INTERVAL = 5 * 365 days;

    uint256 public vaultCount;
    mapping(uint256 => Vault) private _vaults;
    mapping(address => uint256[]) private _ownerVaults;
    mapping(address => uint256[]) private _beneficiaryVaults;

    uint256 private _lock = 1;

    event VaultCreated(uint256 indexed id, address indexed owner, address indexed beneficiary, uint64 interval, uint256 amount);
    event CheckedIn(uint256 indexed id, uint64 at);
    event Deposited(uint256 indexed id, uint256 amount);
    event Withdrawn(uint256 indexed id, uint256 amount);
    event BeneficiaryChanged(uint256 indexed id, address indexed beneficiary);
    event IntervalChanged(uint256 indexed id, uint64 interval);
    event Claimed(uint256 indexed id, address indexed beneficiary, uint256 amount);

    error NotOwner();
    error NotBeneficiary();
    error NotExpired();
    error AlreadyClaimed();
    error BadBeneficiary();
    error BadInterval();
    error NoFunds();
    error InsufficientBalance();
    error TransferFailed();
    error Reentrancy();

    modifier nonReentrant() {
        if (_lock != 1) revert Reentrancy();
        _lock = 2;
        _;
        _lock = 1;
    }

    modifier onlyOwner(uint256 id) {
        if (_vaults[id].owner != msg.sender) revert NotOwner();
        if (_vaults[id].claimed) revert AlreadyClaimed();
        _;
    }

    /// @notice Open a new vault. Any QMS sent with the call is the first deposit.
    function createVault(address beneficiary, uint64 interval) external payable returns (uint256 id) {
        _checkBeneficiary(beneficiary);
        _checkInterval(interval);
        id = ++vaultCount;
        _vaults[id] = Vault(msg.sender, beneficiary, interval, uint64(block.timestamp), false, msg.value);
        _ownerVaults[msg.sender].push(id);
        _beneficiaryVaults[beneficiary].push(id);
        emit VaultCreated(id, msg.sender, beneficiary, interval, msg.value);
    }

    /// @notice Prove you are still around. Resets the countdown.
    function checkIn(uint256 id) external onlyOwner(id) {
        _vaults[id].lastCheckIn = uint64(block.timestamp);
        emit CheckedIn(id, uint64(block.timestamp));
    }

    /// @notice Add funds. Also counts as a check-in.
    function deposit(uint256 id) external payable onlyOwner(id) {
        if (msg.value == 0) revert NoFunds();
        Vault storage v = _vaults[id];
        v.balance += msg.value;
        v.lastCheckIn = uint64(block.timestamp);
        emit Deposited(id, msg.value);
    }

    /// @notice Take funds back at any time. Also counts as a check-in.
    function withdraw(uint256 id, uint256 amount) external onlyOwner(id) nonReentrant {
        Vault storage v = _vaults[id];
        if (amount == 0) revert NoFunds();
        if (amount > v.balance) revert InsufficientBalance();
        v.balance -= amount;
        v.lastCheckIn = uint64(block.timestamp);
        emit Withdrawn(id, amount);
        _send(msg.sender, amount);
    }

    function setBeneficiary(uint256 id, address beneficiary) external onlyOwner(id) {
        _checkBeneficiary(beneficiary);
        _vaults[id].beneficiary = beneficiary;
        _vaults[id].lastCheckIn = uint64(block.timestamp);
        _beneficiaryVaults[beneficiary].push(id);
        emit BeneficiaryChanged(id, beneficiary);
    }

    function setInterval(uint256 id, uint64 interval) external onlyOwner(id) {
        _checkInterval(interval);
        _vaults[id].interval = interval;
        _vaults[id].lastCheckIn = uint64(block.timestamp);
        emit IntervalChanged(id, interval);
    }

    /// @notice Beneficiary collects the whole balance once the owner has been silent too long.
    function claim(uint256 id) external nonReentrant {
        Vault storage v = _vaults[id];
        if (msg.sender != v.beneficiary) revert NotBeneficiary();
        if (v.claimed) revert AlreadyClaimed();
        if (block.timestamp <= uint256(v.lastCheckIn) + v.interval) revert NotExpired();
        uint256 amount = v.balance;
        if (amount == 0) revert NoFunds();
        v.claimed = true;
        v.balance = 0;
        emit Claimed(id, msg.sender, amount);
        _send(msg.sender, amount);
    }

    // ---------------------------------------------------------------- views

    function getVault(uint256 id) external view returns (
        address owner, address beneficiary, uint64 interval, uint64 lastCheckIn,
        bool claimed, uint256 balance, uint256 expiresAt, bool claimable
    ) {
        Vault storage v = _vaults[id];
        expiresAt = uint256(v.lastCheckIn) + v.interval;
        claimable = !v.claimed && v.balance > 0 && block.timestamp > expiresAt;
        return (v.owner, v.beneficiary, v.interval, v.lastCheckIn, v.claimed, v.balance, expiresAt, claimable);
    }

    function vaultsOfOwner(address who) external view returns (uint256[] memory) { return _ownerVaults[who]; }
    function vaultsOfBeneficiary(address who) external view returns (uint256[] memory) { return _beneficiaryVaults[who]; }

    // ------------------------------------------------------------- internals

    function _checkBeneficiary(address b) private view {
        if (b == address(0) || b == msg.sender || b == address(this)) revert BadBeneficiary();
    }

    function _checkInterval(uint64 i) private pure {
        if (i < MIN_INTERVAL || i > MAX_INTERVAL) revert BadInterval();
    }

    function _send(address to, uint256 amount) private {
        (bool ok, ) = payable(to).call{value: amount}("");
        if (!ok) revert TransferFailed();
    }
}
