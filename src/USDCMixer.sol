// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// ------------------------------------
// OpenZeppelin Interfaces
// ------------------------------------
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

// ------------------------------------
// ZK Verifier Interface
// ------------------------------------
interface IVerifier {
    function verifyProof(
        uint[2] calldata a,
        uint[2][2] calldata b,
        uint[2] calldata c,
        uint[4] calldata input // [merkleRoot, nullifierHash, recipient, fee]
    ) external view returns (bool);
}

// ====================================
// USDC Mixer Contract
// ====================================
contract USDCMixer {
    IERC20 public usdc;
    IVerifier public verifier;

    // Fixed deposit amount: 10 USDC (6 decimals)
    uint256 public constant DEPOSIT_AMOUNT = 10 * 10**6;

    // Prevent double-spends
    mapping(bytes32 => bool) public nullifiers;

    // Track valid commitments
    mapping(bytes32 => bool) public commitments;

    constructor(address _usdcAddress, address _verifierAddress) {
        require(_usdcAddress != address(0), "Invalid USDC address");
        require(_verifierAddress != address(0), "Invalid verifier address");

        usdc = IERC20(_usdcAddress);
        verifier = IVerifier(_verifierAddress);
    }

    // ------------------------------------
    // Deposit
    // ------------------------------------
    function deposit(bytes32 _commitment) external {
        require(!commitments[_commitment], "Commitment already exists");

        bool success = usdc.transferFrom(
            msg.sender,
            address(this),
            DEPOSIT_AMOUNT
        );
        require(success, "USDC transfer failed");

        commitments[_commitment] = true;
    }

    // ------------------------------------
    // Withdraw (ZK Proof Required)
    // ------------------------------------
    function withdraw(
        uint[2] memory _proofA,
        uint[2][2] memory _proofB,
        uint[2] memory _proofC,
        bytes32 _root,
        bytes32 _nullifierHash,
        address payable _recipient
    ) external {
        // 1. Double-spend protection
        require(
    !nullifiers[_nullifierHash],
    "Nullifier already used (Double-spend)"
);


        // 2. Public inputs for the verifier
        uint[4] memory publicInputs = [
            uint256(_root),
            uint256(_nullifierHash),
            uint256(uint160(address(_recipient))), // ✅ CORRECT CAST
            0
        ];

        bool proofIsValid = verifier.verifyProof(
            _proofA,
            _proofB,
            _proofC,
            publicInputs
        );
        require(proofIsValid, "Invalid ZK proof");

        // 3. Mark nullifier as spent
        nullifiers[_nullifierHash] = true;

        // 4. Transfer USDC
        bool success = usdc.transfer(_recipient, DEPOSIT_AMOUNT);
        require(success, "USDC withdrawal failed");
    }
}
