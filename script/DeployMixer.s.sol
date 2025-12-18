// script/DeployMixer.s.sol
pragma solidity ^0.8.19;

import "forge-std/Script.sol";
import "../src/USDCMixer.sol";

contract DeployMixer is Script {
    // -------------------------------------------------------------
    // !!! CONFIGURE THESE ADDRESSES FOR THE ARC TESTNET !!!
    // -------------------------------------------------------------
    
    // Replace this with the actual USDC address on the Arc Testnet.
    // Example: address(0x123...C00F)
    address constant ARC_USDC_ADDRESS = 0x3600000000000000000000000000000000000000; // REPLACE WITH YOUR USDC ADDRESS
    
    // Replace this with the address of your deployed ZK-Snark Verifier contract.
    // NOTE: This must be deployed BEFORE the Mixer. Using a dummy for now.
    address constant ZK_VERIFIER_ADDRESS = 0x8765...; // REPLACE WITH DEPLOYED VERIFIER ADDRESS
    
    // -------------------------------------------------------------

    function run() public returns (USDCMixer mixer) {
        // Start the transaction series.
        // vm.startBroadcast() is necessary when you are sending transactions 
        // that change the chain state (like deployment).
        vm.startBroadcast();

        // 1. Deploy the USDCMixer contract
        mixer = new USDCMixer(
            ARC_USDC_ADDRESS,
            ZK_VERIFIER_ADDRESS
        );

        // Optional: Log the address for verification
        console.log("USDCMixer deployed to:", address(mixer));

        // End the transaction series.
        vm.stopBroadcast();
    }
}