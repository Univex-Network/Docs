// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

interface IPQCVerifier {
    function verifySignature(
        bytes32 messageHash,
        bytes calldata pqcSignature,
        bytes32 pqcPubKeyHash,
        uint8 algoId
    ) external pure returns (bool);
}

/**
 * @title UnivexPQCVerifier
 * @notice Hardened verifier for Univex Layer-1 (Chain ID 7932)
 * @dev algoId 1: Domain-bound hash commitment proof:
 *      keccak256(abi.encodePacked(messageHash, pqcSignature)) == pqcPubKeyHash
 *      algoId 2: Reserved for future external/ZK/PQ verifier (disabled until implemented)
 */
contract UnivexPQCVerifier is IPQCVerifier {
    address public immutable admin;
    string public constant verifierVersion = "Univex-PQC-v1.2-Hardened";

    constructor(address _admin) {
        require(_admin != address(0), "Verifier: zero admin");
        admin = _admin;
    }

    function verifySignature(
        bytes32 messageHash,
        bytes calldata pqcSignature,
        bytes32 pqcPubKeyHash,
        uint8 algoId
    ) external pure override returns (bool) {
        if (
            messageHash == bytes32(0) ||
            pqcPubKeyHash == bytes32(0) ||
            pqcSignature.length == 0
        ) {
            return false;
        }

        // Algo 1: Binds messageHash (chainId, contract, sender, to, value, nonce) to pqcSignature
        if (algoId == 1) {
            bytes32 commitment = keccak256(abi.encodePacked(messageHash, pqcSignature));
            return commitment == pqcPubKeyHash;
        }

        // Algo 2 is intentionally rejected until a real cryptographic verifier is wired
        return false;
    }
}

/**
 * @title UnivexPQCToken (UVX)
 * @notice ERC-20 Token with Quantum Vault Lock, Nonce Revocation, and Emergency Pause
 */
contract UnivexPQCToken {
    string public constant name = "UNIVEX";
    string public constant symbol = "UVX";
    uint8 public constant decimals = 18;
    uint256 public totalSupply;

    address public owner;
    address public pqcVerifier;
    bool public paused;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    struct PQCProfile {
        bytes32 pubKeyHash;
        uint8 algoId;
        bool vaultLockEnabled;
        uint256 nonce;
    }

    mapping(address => PQCProfile) public pqcProfiles;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event PQCKeyRegistered(address indexed account, bytes32 pubKeyHash, uint8 algoId);
    event PQCVaultLockToggled(address indexed account, bool enabled);
    event PQCNonceInvalidated(address indexed account, uint256 newNonce);
    event PQCVerifierUpdated(address indexed newVerifier);
    event PQCTransferExecuted(
        address indexed from,
        address indexed to,
        uint256 value,
        uint8 algoId,
        uint256 nonce
    );
    event Paused(address indexed account);
    event Unpaused(address indexed account);

    modifier onlyOwner() {
        require(msg.sender == owner, "UVX: caller is not owner");
        _;
    }

    modifier whenNotPaused() {
        require(!paused, "UVX: token transfers are paused");
        _;
    }

    constructor() {
        owner = msg.sender;

        UnivexPQCVerifier autoVerifier = new UnivexPQCVerifier(msg.sender);
        pqcVerifier = address(autoVerifier);
        emit PQCVerifierUpdated(pqcVerifier);

        uint256 initialSupply = 12_000_000_000 * (10 ** uint256(decimals));
        totalSupply = initialSupply;
        balanceOf[msg.sender] = initialSupply;
        emit Transfer(address(0), msg.sender, initialSupply);
    }

    function transfer(address to, uint256 value) external whenNotPaused returns (bool) {
        require(
            !pqcProfiles[msg.sender].vaultLockEnabled,
            "UVX: Quantum Vault Lock active; use transferWithPQC"
        );
        _transfer(msg.sender, to, value);
        return true;
    }

    function approve(address spender, uint256 value) external whenNotPaused returns (bool) {
        require(spender != address(0), "UVX: approve to zero address");
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) external whenNotPaused returns (bool) {
        require(
            !pqcProfiles[from].vaultLockEnabled,
            "UVX: sender Quantum Vault Lock active"
        );
        uint256 currentAllowance = allowance[from][msg.sender];
        require(currentAllowance >= value, "UVX: insufficient allowance");

        unchecked {
            allowance[from][msg.sender] = currentAllowance - value;
        }
        _transfer(from, to, value);
        return true;
    }

    function _transfer(address from, address to, uint256 value) internal {
        require(from != address(0), "UVX: transfer from zero address");
        require(to != address(0), "UVX: transfer to zero address");

        uint256 senderBalance = balanceOf[from];
        require(senderBalance >= value, "UVX: insufficient balance");

        unchecked {
            balanceOf[from] = senderBalance - value;
            balanceOf[to] += value;
        }
        emit Transfer(from, to, value);
    }

    function registerPQCKey(bytes32 pubKeyHash, uint8 algoId) external whenNotPaused {
        require(pubKeyHash != bytes32(0), "UVX: invalid PQC key hash");
        require(algoId == 1, "UVX: unsupported PQC algorithm");

        PQCProfile storage profile = pqcProfiles[msg.sender];
        profile.pubKeyHash = pubKeyHash;
        profile.algoId = algoId;

        emit PQCKeyRegistered(msg.sender, pubKeyHash, algoId);
    }

    function setQuantumVaultLock(bool enabled) external whenNotPaused {
        if (enabled) {
            require(pqcVerifier != address(0), "UVX: PQC Verifier not active");
            require(
                pqcProfiles[msg.sender].pubKeyHash != bytes32(0),
                "UVX: register PQC key first"
            );
        }
        pqcProfiles[msg.sender].vaultLockEnabled = enabled;
        emit PQCVaultLockToggled(msg.sender, enabled);
    }

    function invalidatePQCNonce() external whenNotPaused {
        uint256 nextNonce;
        unchecked {
            nextNonce = pqcProfiles[msg.sender].nonce + 1;
        }
        pqcProfiles[msg.sender].nonce = nextNonce;
        emit PQCNonceInvalidated(msg.sender, nextNonce);
    }

    function transferWithPQC(
        address to,
        uint256 value,
        bytes calldata pqcSignature
    ) external whenNotPaused returns (bool) {
        require(pqcVerifier != address(0), "UVX: PQC Verifier not set");

        PQCProfile storage profile = pqcProfiles[msg.sender];
        require(profile.pubKeyHash != bytes32(0), "UVX: PQC key not registered");

        uint256 currentNonce = profile.nonce;
        bytes32 msgHash = keccak256(
            abi.encode(block.chainid, address(this), msg.sender, to, value, currentNonce)
        );

        bool valid = IPQCVerifier(pqcVerifier).verifySignature(
            msgHash,
            pqcSignature,
            profile.pubKeyHash,
            profile.algoId
        );
        require(valid, "UVX: invalid PQC signature");

        unchecked {
            profile.nonce = currentNonce + 1;
        }
        _transfer(msg.sender, to, value);
        emit PQCTransferExecuted(msg.sender, to, value, profile.algoId, currentNonce);
        return true;
    }

    function pause() external onlyOwner {
        paused = true;
        emit Paused(msg.sender);
    }

    function unpause() external onlyOwner {
        paused = false;
        emit Unpaused(msg.sender);
    }

    function setPQCVerifier(address _newVerifier) external onlyOwner {
        require(_newVerifier != address(0), "UVX: zero verifier address");
        pqcVerifier = _newVerifier;
        emit PQCVerifierUpdated(_newVerifier);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "UVX: zero owner address");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }
}
