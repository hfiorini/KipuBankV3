// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console} from "forge-std/Test.sol";
import {KipuBankV3} from "../src/KipuBankV3.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IUniswapV2Router02} from "@uniswap/v2-periphery/contracts/interfaces/IUniswapV2Router02.sol";

contract KipuBankV3Test is Test {
    KipuBankV3 public bank;

    // Mainnet addresses
    address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    address constant DAI = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    address constant UNISWAP_ROUTER = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;
    address constant ETH_USD_PRICE_FEED = 0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419;

    // Test users
    address public user1;
    address public user2;
    address public admin;

    // Test constants
    uint256 constant WITHDRAWAL_LIMIT = 10_000 * 1e6; // 10k USDC
    uint256 constant BANK_CAP = 1_000_000 * 1e6; // 1M USDC
    uint256 constant INITIAL_ETH = 100 ether;
    uint256 constant INITIAL_USDC = 100_000 * 1e6;

    function setUp() public {
        // Fork mainnet
        string memory rpc = vm.envString("MAINNET_RPC_URL");
        vm.createSelectFork(rpc);

        // Setup accounts
        admin = makeAddr("admin");
        user1 = makeAddr("user1");
        user2 = makeAddr("user2");

        // Deploy contract
        vm.prank(admin);
        bank = new KipuBankV3(
            WITHDRAWAL_LIMIT,
            BANK_CAP,
            ETH_USD_PRICE_FEED,
            UNISWAP_ROUTER,
            USDC
        );

        // Fund users
        vm.deal(user1, INITIAL_ETH);
        vm.deal(user2, INITIAL_ETH);
        deal(USDC, user1, INITIAL_USDC);
        deal(USDC, user2, INITIAL_USDC);
        deal(DAI, user1, 100_000 ether);
    }

    /*//////////////////////////////////////////////////////////////
                        CONSTRUCTOR TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Constructor() public view {
        assertEq(bank.WITHDRAWAL_LIMIT_USD(), WITHDRAWAL_LIMIT);
        assertEq(bank.BANK_CAP_USD(), BANK_CAP);
        assertEq(address(bank.ETH_USD_PRICE_FEED()), ETH_USD_PRICE_FEED);
        assertEq(address(bank.UNISWAP_ROUTER()), UNISWAP_ROUTER);
        assertEq(bank.USDC(), USDC);
        assertEq(bank.getSlippage(), 100); // Default 1%
    }

    function test_ConstructorRevertsWithZeroAddress() public {
        vm.startPrank(admin);
        
        vm.expectRevert(KipuBankV3.KipuBankV3__InvalidAddress.selector);
        new KipuBankV3(WITHDRAWAL_LIMIT, BANK_CAP, address(0), UNISWAP_ROUTER, USDC);

        vm.expectRevert(KipuBankV3.KipuBankV3__InvalidAddress.selector);
        new KipuBankV3(WITHDRAWAL_LIMIT, BANK_CAP, ETH_USD_PRICE_FEED, address(0), USDC);

        vm.expectRevert(KipuBankV3.KipuBankV3__InvalidAddress.selector);
        new KipuBankV3(WITHDRAWAL_LIMIT, BANK_CAP, ETH_USD_PRICE_FEED, UNISWAP_ROUTER, address(0));
        
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                        DEPOSIT ETH TESTS
    //////////////////////////////////////////////////////////////*/

    function test_DepositETH() public {
        uint256 depositAmount = 1 ether;
        
        vm.prank(user1);
        bank.depositETH{value: depositAmount}();

        (uint256 deposited, uint256 pending) = bank.getVaultBalance(user1);
        
        assertTrue(deposited > 0, "Deposit should be greater than 0");
        assertEq(pending, 0, "Pending should be 0");
        assertEq(bank.getTotalDeposits(), 1);
    }

    function test_DepositETHMultipleTimes() public {
        vm.startPrank(user1);
        
        bank.depositETH{value: 1 ether}();
        (uint256 balance1,) = bank.getVaultBalance(user1);
        
        bank.depositETH{value: 0.5 ether}();
        (uint256 balance2,) = bank.getVaultBalance(user1);
        
        vm.stopPrank();

        assertTrue(balance2 > balance1, "Second deposit should increase balance");
        assertEq(bank.getTotalDeposits(), 2);
    }

    function test_DepositETHRevertsWhenZero() public {
        vm.prank(user1);
        vm.expectRevert(KipuBankV3.KipuBankV3__AmountMustBeGreaterThanZero.selector);
        bank.depositETH{value: 0}();
    }

    function test_DepositETHRevertsWhenPaused() public {
        vm.prank(admin);
        bank.pause();

        vm.prank(user1);
        vm.expectRevert();
        bank.depositETH{value: 1 ether}();
    }

    /*//////////////////////////////////////////////////////////////
                        DEPOSIT USDC TESTS
    //////////////////////////////////////////////////////////////*/

    function test_DepositUSDC() public {
        uint256 depositAmount = 1000 * 1e6; // 1000 USDC

        vm.startPrank(user1);
        IERC20(USDC).approve(address(bank), depositAmount);
        bank.depositUSDC(depositAmount);
        vm.stopPrank();

        (uint256 deposited,) = bank.getVaultBalance(user1);
        assertEq(deposited, depositAmount);
        assertEq(bank.getTotalBankBalance(), depositAmount);
    }

    function test_DepositUSDCRevertsWithoutApproval() public {
        vm.prank(user1);
        vm.expectRevert();
        bank.depositUSDC(1000 * 1e6);
    }

    function test_DepositUSDCRevertsWhenZero() public {
        vm.prank(user1);
        vm.expectRevert(KipuBankV3.KipuBankV3__AmountMustBeGreaterThanZero.selector);
        bank.depositUSDC(0);
    }

    /*//////////////////////////////////////////////////////////////
                        DEPOSIT TOKEN TESTS
    //////////////////////////////////////////////////////////////*/

    function test_DepositToken() public {
        uint256 depositAmount = 1000 ether; // 1000 DAI

        vm.startPrank(user1);
        IERC20(DAI).approve(address(bank), depositAmount);
        bank.depositToken(DAI, depositAmount);
        vm.stopPrank();

        (uint256 deposited,) = bank.getVaultBalance(user1);
        assertTrue(deposited > 0, "Should have USDC balance after DAI swap");
    }

    function test_DepositTokenRevertsWithZeroAddress() public {
        vm.prank(user1);
        vm.expectRevert(KipuBankV3.KipuBankV3__InvalidAddress.selector);
        bank.depositToken(address(0), 1000 ether);
    }

    function test_DepositTokenRevertsWithUSDC() public {
        vm.prank(user1);
        vm.expectRevert(KipuBankV3.KipuBankV3__InvalidAddress.selector);
        bank.depositToken(USDC, 1000 * 1e6);
    }

    /*//////////////////////////////////////////////////////////////
                        WITHDRAWAL TESTS
    //////////////////////////////////////////////////////////////*/

    function test_WithdrawAndClaim() public {
        // Deposit first
        uint256 depositAmount = 5000 * 1e6;
        vm.startPrank(user1);
        IERC20(USDC).approve(address(bank), depositAmount);
        bank.depositUSDC(depositAmount);

        // Request withdrawal
        uint256 withdrawAmount = 1000 * 1e6;
        bank.withdraw(withdrawAmount);

        (uint256 deposited, uint256 pending) = bank.getVaultBalance(user1);
        assertEq(deposited, depositAmount - withdrawAmount);
        assertEq(pending, withdrawAmount);

        // Claim withdrawal
        uint256 balanceBefore = IERC20(USDC).balanceOf(user1);
        bank.claimWithdrawal();
        uint256 balanceAfter = IERC20(USDC).balanceOf(user1);

        assertEq(balanceAfter - balanceBefore, withdrawAmount);
        (,uint256 pendingAfter) = bank.getVaultBalance(user1);
        assertEq(pendingAfter, 0);
        
        vm.stopPrank();
    }

    function test_WithdrawRevertsWithInsufficientBalance() public {
        vm.startPrank(user1);
        IERC20(USDC).approve(address(bank), 1000 * 1e6);
        bank.depositUSDC(1000 * 1e6);

        vm.expectRevert();
        bank.withdraw(2000 * 1e6);
        vm.stopPrank();
    }

    function test_WithdrawRevertsWhenExceedsLimit() public {
        // Deposit large amount
        uint256 largeAmount = 50_000 * 1e6;
        vm.startPrank(user1);
        IERC20(USDC).approve(address(bank), largeAmount);
        bank.depositUSDC(largeAmount);

        // Try to withdraw more than limit
        vm.expectRevert();
        bank.withdraw(WITHDRAWAL_LIMIT + 1);
        vm.stopPrank();
    }

    function test_ClaimWithdrawalRevertsWithNoPending() public {
        vm.prank(user1);
        vm.expectRevert(KipuBankV3.KipuBankV3__NoPendingWithdrawals.selector);
        bank.claimWithdrawal();
    }

    /*//////////////////////////////////////////////////////////////
                        BANK CAP TESTS
    //////////////////////////////////////////////////////////////*/

    function test_DepositRevertsWhenExceedsBankCap() public {
        // Set bank cap to small amount for testing
        vm.prank(admin);
        KipuBankV3 smallBank = new KipuBankV3(
            WITHDRAWAL_LIMIT,
            1000 * 1e6, // 1000 USDC cap
            ETH_USD_PRICE_FEED,
            UNISWAP_ROUTER,
            USDC
        );

        // Try to deposit more than cap
        vm.startPrank(user1);
        IERC20(USDC).approve(address(smallBank), 2000 * 1e6);
        vm.expectRevert();
        smallBank.depositUSDC(2000 * 1e6);
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                        ADMIN FUNCTIONS TESTS
    //////////////////////////////////////////////////////////////*/

    function test_SetSlippage() public {
        vm.prank(admin);
        bank.setSlippage(200); // 2%

        assertEq(bank.getSlippage(), 200);
    }

    function test_SetSlippageRevertsWhenTooHigh() public {
        vm.prank(admin);
        vm.expectRevert();
        bank.setSlippage(600); // 6% - exceeds max
    }

    function test_SetSlippageRevertsWhenNotAdmin() public {
        vm.prank(user1);
        vm.expectRevert();
        bank.setSlippage(200);
    }

    function test_Pause() public {
        vm.prank(admin);
        bank.pause();

        assertTrue(bank.paused());
    }

    function test_Unpause() public {
        vm.startPrank(admin);
        bank.pause();
        bank.unpause();
        vm.stopPrank();

        assertFalse(bank.paused());
    }

    function test_PauseRevertsWhenNotOperator() public {
        vm.prank(user1);
        vm.expectRevert();
        bank.pause();
    }

    /*//////////////////////////////////////////////////////////////
                        VIEW FUNCTIONS TESTS
    //////////////////////////////////////////////////////////////*/

    function test_GetVaultBalance() public {
        vm.startPrank(user1);
        IERC20(USDC).approve(address(bank), 1000 * 1e6);
        bank.depositUSDC(1000 * 1e6);
        vm.stopPrank();

        (uint256 deposited, uint256 pending) = bank.getVaultBalance(user1);
        assertEq(deposited, 1000 * 1e6);
        assertEq(pending, 0);
    }

    function test_GetETHPrice() public view {
        uint256 price = bank.getETHPrice();
        assertTrue(price > 0, "ETH price should be greater than 0");
    }

    function test_GetTotalBankBalance() public {
        vm.startPrank(user1);
        IERC20(USDC).approve(address(bank), 1000 * 1e6);
        bank.depositUSDC(1000 * 1e6);
        vm.stopPrank();

        assertEq(bank.getTotalBankBalance(), 1000 * 1e6);
    }

    /*//////////////////////////////////////////////////////////////
                        INTEGRATION TESTS
    //////////////////////////////////////////////////////////////*/

    function test_MultipleUsersDepositsAndWithdrawals() public {
        // User1 deposits ETH
        vm.prank(user1);
        bank.depositETH{value: 1 ether}();

        // User2 deposits USDC
        vm.startPrank(user2);
        IERC20(USDC).approve(address(bank), 5000 * 1e6);
        bank.depositUSDC(5000 * 1e6);
        vm.stopPrank();

        // Verify balances
        (uint256 user1Bal,) = bank.getVaultBalance(user1);
        (uint256 user2Bal,) = bank.getVaultBalance(user2);

        assertTrue(user1Bal > 0);
        assertEq(user2Bal, 5000 * 1e6);

        // User1 withdraws
        vm.startPrank(user1);
        bank.withdraw(user1Bal / 2);
        bank.claimWithdrawal();
        vm.stopPrank();

        // Verify user2 balance unchanged
        (uint256 user2BalAfter,) = bank.getVaultBalance(user2);
        assertEq(user2BalAfter, 5000 * 1e6);
    }

    function test_DepositAfterWithdrawal() public {
        vm.startPrank(user1);
        
        // Initial deposit
        IERC20(USDC).approve(address(bank), 10_000 * 1e6);
        bank.depositUSDC(5000 * 1e6);

        // Withdraw some
        bank.withdraw(2000 * 1e6);
        bank.claimWithdrawal();

        // Deposit more
        bank.depositUSDC(3000 * 1e6);

        (uint256 finalBalance,) = bank.getVaultBalance(user1);
        assertEq(finalBalance, 6000 * 1e6); // 5000 - 2000 + 3000
        
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                        FUZZ TESTS
    //////////////////////////////////////////////////////////////*/

    function testFuzz_DepositUSDC(uint256 amount) public {
        // Bound to reasonable values
        amount = bound(amount, 1, INITIAL_USDC);

        vm.startPrank(user1);
        IERC20(USDC).approve(address(bank), amount);
        bank.depositUSDC(amount);
        vm.stopPrank();

        (uint256 deposited,) = bank.getVaultBalance(user1);
        assertEq(deposited, amount);
    }

    function testFuzz_WithdrawAndClaim(uint256 depositAmount, uint256 withdrawAmount) public {
        // Bound amounts
        depositAmount = bound(depositAmount, 100 * 1e6, INITIAL_USDC);
        withdrawAmount = bound(withdrawAmount, 1, depositAmount);
        
        // Ensure withdrawal doesn't exceed limit
        if (withdrawAmount > WITHDRAWAL_LIMIT) {
            withdrawAmount = WITHDRAWAL_LIMIT;
        }

        vm.startPrank(user1);
        
        // Deposit
        IERC20(USDC).approve(address(bank), depositAmount);
        bank.depositUSDC(depositAmount);

        // Withdraw
        bank.withdraw(withdrawAmount);
        
        // Verify pending
        (, uint256 pending) = bank.getVaultBalance(user1);
        assertEq(pending, withdrawAmount);

        // Claim
        bank.claimWithdrawal();
        
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                        RECEIVE FUNCTION TEST
    //////////////////////////////////////////////////////////////*/

    function test_ReceiveRevertsDirectTransfer() public {
        vm.prank(user1);
        vm.expectRevert(); // or vm.expectRevert("Your error message")
        payable(address(bank)).transfer(1 ether);
        
    }
}