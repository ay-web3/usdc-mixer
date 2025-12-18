// test/USDCMixer.t.sol
// Note: This code uses explicit relative paths for OpenZeppelin to resolve compiler issues.

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// ------------------------------------
// Foundry Test Utilities
// ------------------------------------
import "forge-std/Test.sol";

// ------------------------------------
// Contracts Under Test
// ------------------------------------
import "../src/USDCMixer.sol";

// ------------------------------------
// OpenZeppelin (via local lib folder)
// ------------------------------------
import "../lib/openzeppelin-contracts/contracts/token/ERC20/ERC20.sol";
import "../lib/openzeppelin-contracts/contracts/access/Ownable.sol";


// =====================================================
// Mock USDC Token (6 decimals) - Used ONLY for testing
// =====================================================
contract MockUSDC is ERC20, Ownable {

    constructor() ERC20("Mock USD Coin", "mUSDC") {
        // Set owner using the internal function (fixes v4/v5 constructor issues)
        _transferOwnership(msg.sender);

        // Mint 1,000,000 mUSDC to test contract
        _mint(msg.sender, 1_000_000 * 10**6);
    }

    // Allow minting for test setup
    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
    }
}


// =====================================================
// USDC Mixer Test Suite
// =====================================================
contract USDCMixerTest is Test {

    MockUSDC usdc;
    USDCMixer mixer;

    // Foundry default user address
    address constant USER = address(1);

    // 10 USDC (6 decimals)
    uint256 constant DEPOSIT_AMOUNT = 10 * 10**6;
    
    // Address used to mock the IVerifier contract
    address constant VERIFIER_MOCK = address(0x5678);

    function setUp() public {
        // 1. Deploy Mock USDC
        usdc = new MockUSDC();

        // 2. Deploy Mixer with Mock USDC and the Mock Verifier address
        mixer = new USDCMixer(address(usdc), VERIFIER_MOCK);

        // 3. Fund USER with USDC
        vm.prank(usdc.owner());
        usdc.mint(USER, DEPOSIT_AMOUNT * 2);
    }

    // ------------------------------------
    // Test: Successful Deposit
    // ------------------------------------
    function testDeposit_Success() public {
        vm.startPrank(USER);

        // Approve mixer
        usdc.approve(address(mixer), DEPOSIT_AMOUNT);

        // Dummy commitment
        bytes32 commitment = bytes32(uint256(12345));

        // Deposit
        mixer.deposit(commitment);

        // Assertions
        assertEq(
            usdc.balanceOf(address(mixer)),
            DEPOSIT_AMOUNT,
            "Mixer balance incorrect"
        );

        assertEq(
            usdc.balanceOf(USER),
            DEPOSIT_AMOUNT,
            "User balance incorrect"
        );

        assertTrue(
            mixer.commitments(commitment),
            "Commitment not recorded"
        );

        vm.stopPrank();
    }

    // ------------------------------------
    // Test: Revert if no approval
    // ------------------------------------
    function testDeposit_Fail_NoApproval() public {
        vm.prank(USER);
        vm.expectRevert();

        bytes32 commitment = bytes32(uint256(54321));
        mixer.deposit(commitment);
    }
    
    // ------------------------------------
    // Test: Successful Withdrawal (using a mocked ZK Proof)
    // ------------------------------------
    function testWithdraw_Success() public {
        // --- 1. SETUP: Perform a successful deposit first ---
        vm.startPrank(USER);
        usdc.approve(address(mixer), DEPOSIT_AMOUNT);
        bytes32 depositCommitment = bytes32(uint256(999));
        mixer.deposit(depositCommitment);
        vm.stopPrank();
        // --- 2. SETUP: Mock the Verifier (Always returns TRUE) ---
        // Get the function selector for the verifyProof function
        bytes4 selector = IVerifier(VERIFIER_MOCK).verifyProof.selector;
        
        // Mock the return value (abi.encode(true)) for the VERIFIER_MOCK address
        vm.mockCall(
            VERIFIER_MOCK, 
            abi.encodeWithSelector(selector), 
            abi.encode(true)
        );

        // --- 3. ACTION: Prepare Withdrawal Inputs ---
        bytes32 withdrawalNullifier = bytes32(uint256(777)); // Unique secret part
        address payable recipient = payable(address(0xAAAA)); // Recipient address
        
        // Prepare dummy ZK-Proof inputs
        uint[2] memory proofA; 
        uint[2][2] memory proofB;
        uint[2] memory proofC;
        bytes32 merkleRoot = bytes32(uint256(99999)); 

        // --- 4. ACTION: Perform Withdrawal ---
        // Sender is a new, random address (address(0xBEEF)) for privacy
        vm.prank(address(0xBEEF)); 
        uint256 mixerBalanceBefore = usdc.balanceOf(address(mixer));
        
        mixer.withdraw(
            proofA, 
            proofB, 
            proofC, 
            merkleRoot, 
            withdrawalNullifier, 
            recipient
        );

        // --- 5. ASSERTIONS ---
        // Mixer balance must decrease by DEPOSIT_AMOUNT
        assertEq(
            usdc.balanceOf(address(mixer)),
            mixerBalanceBefore - DEPOSIT_AMOUNT,
            "Mixer balance didn't decrease"
        );
        
        // Recipient must receive the DEPOSIT_AMOUNT
        assertEq(
            usdc.balanceOf(recipient),
            DEPOSIT_AMOUNT,
            "Recipient didn't receive funds"
        );
        
        // Nullifier must be marked as used (prevents double-spend)
        assertTrue(
            mixer.nullifiers(withdrawalNullifier),
            "Nullifier not recorded"
        );
    }
    
    // ------------------------------------
    // Test: Fail if nullifier is reused
    // ------------------------------------
    function testWithdraw_Fail_DoubleSpend() public {
        // Setup: Perform a successful withdrawal (using the same logic as testWithdraw_Success)
        vm.startPrank(USER);
        usdc.approve(address(mixer), DEPOSIT_AMOUNT);
        bytes32 depositCommitment = bytes32(uint256(999));
        mixer.deposit(depositCommitment);
        vm.stopPrank();

        // Mock the verifier to return true for the first call
        bytes4 selector = IVerifier(VERIFIER_MOCK).verifyProof.selector;
        vm.mockCall(VERIFIER_MOCK, abi.encodeWithSelector(selector), abi.encode(true));

        bytes32 sharedNullifier = bytes32(uint256(111));
        address payable recipient = payable(address(0xAAAA));
        uint[2] memory proofA; uint[2][2] memory proofB; uint[2] memory proofC; bytes32 merkleRoot = bytes32(uint256(99999));
        
        // FIRST WITHDRAWAL (Success)
        vm.prank(address(0xBEEF));
        mixer.withdraw(proofA, proofB, proofC, merkleRoot, sharedNullifier, recipient);

        // SECOND WITHDRAWAL (Should Fail)
        vm.expectRevert("Nullifier already used (Double-spend)");
        vm.prank(address(0xCAFE));
        mixer.withdraw(proofA, proofB, proofC, merkleRoot, sharedNullifier, recipient); // Same nullifier is used
    }
}