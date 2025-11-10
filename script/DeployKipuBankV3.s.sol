// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {KipuBankV3} from "../src/KipuBankV3.sol";

/**
 * @title DeployKipuBankV3
 * @notice Deployment script for KipuBankV3 contract
 * @dev Use with: forge script script/DeployKipuBankV3.s.sol --rpc-url <RPC> --broadcast
 */
contract DeployKipuBankV3 is Script {
    // Mainnet addresses
    address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant UNISWAP_ROUTER = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;
    address constant ETH_USD_PRICE_FEED = 0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419;

    // Deployment parameters
    uint256 constant WITHDRAWAL_LIMIT = 10_000 * 1e6; // 10,000 USDC
    uint256 constant BANK_CAP = 1_000_000 * 1e6; // 1,000,000 USDC

    function run() external returns (KipuBankV3) {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        
        vm.startBroadcast(deployerPrivateKey);

        console.log("Deploying KipuBankV3...");
        console.log("Deployer:", vm.addr(deployerPrivateKey));

        KipuBankV3 bank = new KipuBankV3(
            WITHDRAWAL_LIMIT,
            BANK_CAP,
            ETH_USD_PRICE_FEED,
            UNISWAP_ROUTER,
            USDC
        );

        console.log("KipuBankV3 deployed at:", address(bank));
        console.log("Withdrawal Limit:", WITHDRAWAL_LIMIT);
        console.log("Bank Cap:", BANK_CAP);
        console.log("USDC:", USDC);
        console.log("Uniswap Router:", UNISWAP_ROUTER);
        console.log("ETH/USD Price Feed:", ETH_USD_PRICE_FEED);

        vm.stopBroadcast();

        return bank;
    }
}