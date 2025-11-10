// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {KipuBankV3} from "../src/KipuBankV3.sol";

/**
 * @title DeployKipuBankV3Sepolia
 * @notice Deployment script for KipuBankV3 on Sepolia testnet
 * @dev Use with: forge script script/DeployKipuBankV3Sepolia.s.sol --rpc-url $SEPOLIA_RPC_URL --broadcast --verify
 */
contract DeployKipuBankV3Sepolia is Script {
    // Sepolia addresses
    address constant USDC = 0x1c7D4B196Cb0C7B01d743Fbc6116a902379C7238; // Sepolia USDC
    address constant UNISWAP_ROUTER = 0xC532a74256D3Db42D0Bf7a0400fEFDbad7694008; // Sepolia Uniswap V2 Router
    address constant ETH_USD_PRICE_FEED = 0x694AA1769357215DE4FAC081bf1f309aDC325306; // Sepolia ETH/USD Feed

    // Deployment parameters
    uint256 constant WITHDRAWAL_LIMIT = 10_000 * 1e6; // 10,000 USDC
    uint256 constant BANK_CAP = 1_000_000 * 1e6; // 1,000,000 USDC

    function run() external returns (KipuBankV3) {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        console.log("===========================================");
        console.log("Deploying KipuBankV3 to Sepolia Testnet...");
        console.log("===========================================");
        console.log("Deployer:", deployer);
        console.log("Balance:", deployer.balance / 1e18, "ETH");
        console.log("");

        vm.startBroadcast(deployerPrivateKey);

        KipuBankV3 bank = new KipuBankV3(
            WITHDRAWAL_LIMIT,
            BANK_CAP,
            ETH_USD_PRICE_FEED,
            UNISWAP_ROUTER,
            USDC
        );

        vm.stopBroadcast();

        console.log("===========================================");
        console.log("Deployment Successful!");
        console.log("===========================================");
        console.log("KipuBankV3 address:", address(bank));
        console.log("Withdrawal Limit:", WITHDRAWAL_LIMIT / 1e6, "USDC");
        console.log("Bank Cap:", BANK_CAP / 1e6, "USDC");
        console.log("");
        console.log("Contract Addresses:");
        console.log("- USDC:", USDC);
        console.log("- Uniswap Router:", UNISWAP_ROUTER);
        console.log("- ETH/USD Price Feed:", ETH_USD_PRICE_FEED);
        console.log("");
        console.log("Etherscan URL:");
        console.log("https://sepolia.etherscan.io/address/", address(bank));
        console.log("===========================================");

        return bank;
    }
}