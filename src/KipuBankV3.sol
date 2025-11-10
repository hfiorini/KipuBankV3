// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import {IUniswapV2Router02} from "@uniswap/v2-periphery/contracts/interfaces/IUniswapV2Router02.sol";

/**
 * @title KipuBankV3
 * @author Hernan Fiorini
 * @notice Advanced DeFi multi-token vault with Uniswap V2 integration for automatic token swaps to USDC
 * @dev Extends KipuBankV2 functionality by adding automatic token swapping capabilities
 * 
 * New Features in V3:
 * - Accepts any ERC20 token supported by Uniswap V2
 * - Automatically swaps deposited tokens to USDC
 * - Maintains all KipuBankV2 security features and patterns
 * - Respects bank cap after swap execution
 * - Direct USDC deposits stored without swapping
 * 
 * Security Considerations:
 * - All token approvals are minimized and cleared after use
 * - Slippage protection on swaps (configurable by admin)
 * - ReentrancyGuard on all external state-changing functions
 * - Bank cap checked after swap execution to prevent over-deposits
 */
contract KipuBankV3 is AccessControl, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    /*//////////////////////////////////////////////////////////////
                                STRUCTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Represents a user's vault state for USDC deposits
     * @dev All deposits are converted to USDC and stored in this structure
     * @param deposited Amount currently deposited in USDC (6 decimals)
     * @param pendingWithdrawal Amount marked for withdrawal in USDC (6 decimals)
     */
    struct VaultBalance {
        uint256 deposited;
        uint256 pendingWithdrawal;
    }

    /*//////////////////////////////////////////////////////////////
                                ENUMS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Transaction type for event logging
     */
    enum TransactionType {
        DEPOSIT_ETH,
        DEPOSIT_USDC,
        DEPOSIT_TOKEN_SWAPPED,
        WITHDRAWAL_REQUESTED,
        WITHDRAWAL_CLAIMED
    }

    /*//////////////////////////////////////////////////////////////
                            CONSTANTS
    //////////////////////////////////////////////////////////////*/

    /// @notice Role identifier for administrators
    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");

    /// @notice Role identifier for operators
    bytes32 public constant OPERATOR_ROLE = keccak256("OPERATOR_ROLE");

    /// @notice Address representing native ETH
    address public constant NATIVE_TOKEN = address(0);

    /// @notice USDC decimals (standard)
    uint8 public constant USDC_DECIMALS = 6;

    /// @notice Maximum staleness allowed for price feeds
    uint256 public constant PRICE_FEED_TIMEOUT = 1 hours;

    /// @notice Chainlink price feed decimals
    uint8 public constant CHAINLINK_DECIMALS = 8;

    /// @notice ETH decimals
    uint8 public constant ETH_DECIMALS = 18;

    /// @notice Default slippage tolerance (1% = 100 basis points)
    uint256 public constant DEFAULT_SLIPPAGE_BPS = 100;

    /// @notice Maximum slippage tolerance (5% = 500 basis points)
    uint256 public constant MAX_SLIPPAGE_BPS = 500;

    /// @notice Basis points denominator (100% = 10000 basis points)
    uint256 public constant BPS_DENOMINATOR = 10000;

    /*//////////////////////////////////////////////////////////////
                            IMMUTABLES
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Maximum withdrawal limit in USDC (6 decimals)
     * @dev Example: 10,000 USD = 10_000_000_000
     */
    uint256 public immutable WITHDRAWAL_LIMIT_USD;

    /**
     * @notice Maximum bank capacity in USDC (6 decimals)
     * @dev Example: 1,000,000 USD = 1_000_000_000_000
     */
    uint256 public immutable BANK_CAP_USD;

    /**
     * @notice Chainlink ETH/USD price feed
     */
    AggregatorV3Interface public immutable ETH_USD_PRICE_FEED;

    /**
     * @notice Uniswap V2 Router for token swaps
     */
    IUniswapV2Router02 public immutable UNISWAP_ROUTER;

    /**
     * @notice USDC token address
     */
    address public immutable USDC;

    /*//////////////////////////////////////////////////////////////
                            STATE VARIABLES
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Vault balances stored in USDC
     * @dev Maps user address => VaultBalance
     */
    mapping(address user => VaultBalance) private s_vaults;

    /**
     * @notice Slippage tolerance in basis points
     * @dev Default 100 (1%), max 500 (5%)
     */
    uint256 private s_slippageBps;

    /**
     * @notice Total number of deposits
     */
    uint256 private s_totalDeposits;

    /**
     * @notice Total number of withdrawals
     */
    uint256 private s_totalWithdrawals;

    /**
     * @notice Total USDC balance in the bank
     */
    uint256 private s_totalBankBalance;

    /*//////////////////////////////////////////////////////////////
                                EVENTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Emitted when ETH is deposited and swapped to USDC
     * @param user Address of the depositing user
     * @param ethAmount Amount of ETH deposited
     * @param usdcReceived Amount of USDC received from swap
     * @param newBalance New total balance in USDC
     */
    event ETHDeposited(
        address indexed user,
        uint256 ethAmount,
        uint256 usdcReceived,
        uint256 newBalance
    );

    /**
     * @notice Emitted when USDC is deposited directly
     * @param user Address of the depositing user
     * @param amount Amount of USDC deposited
     * @param newBalance New total balance in USDC
     */
    event USDCDeposited(
        address indexed user,
        uint256 amount,
        uint256 newBalance
    );

    /**
     * @notice Emitted when a token is deposited and swapped to USDC
     * @param user Address of the depositing user
     * @param token Address of the deposited token
     * @param tokenAmount Amount of tokens deposited
     * @param usdcReceived Amount of USDC received from swap
     * @param newBalance New total balance in USDC
     */
    event TokenSwappedAndDeposited(
        address indexed user,
        address indexed token,
        uint256 tokenAmount,
        uint256 usdcReceived,
        uint256 newBalance
    );

    /**
     * @notice Emitted when a withdrawal is requested
     * @param user Address of the user
     * @param amount Amount in USDC requested
     * @param newBalance New deposited balance
     */
    event WithdrawalRequested(
        address indexed user,
        uint256 amount,
        uint256 newBalance
    );

    /**
     * @notice Emitted when a withdrawal is claimed
     * @param user Address of the user
     * @param amount Amount in USDC claimed
     */
    event WithdrawalClaimed(
        address indexed user,
        uint256 amount
    );

    /**
     * @notice Emitted when slippage tolerance is updated
     * @param oldSlippage Previous slippage in basis points
     * @param newSlippage New slippage in basis points
     */
    event SlippageUpdated(uint256 oldSlippage, uint256 newSlippage);

    /*//////////////////////////////////////////////////////////////
                                ERRORS
    //////////////////////////////////////////////////////////////*/

    /// @notice Thrown when a zero amount is provided
    error KipuBankV3__AmountMustBeGreaterThanZero();
    
    /**
     * @notice Thrown when a deposit would exceed bank capacity
     * @param currentCapUSD Current total after deposit
     * @param maxCapUSD Maximum allowed capacity
     */
    error KipuBankV3__DepositExceedsBankCap(uint256 currentCapUSD, uint256 maxCapUSD);
    
    /**
     * @notice Thrown when withdrawal exceeds limit
     * @param amountUSD Requested withdrawal amount
     * @param limitUSD Maximum allowed
     */
    error KipuBankV3__WithdrawalExceedsLimit(uint256 amountUSD, uint256 limitUSD);
    
    /**
     * @notice Thrown when insufficient balance
     * @param requested Amount requested
     * @param available Amount available
     */
    error KipuBankV3__InsufficientBalance(uint256 requested, uint256 available);
    
    /// @notice Thrown when no pending withdrawal exists
    error KipuBankV3__NoPendingWithdrawals();
    
    /// @notice Thrown when ETH transfer fails
    error KipuBankV3__TransferFailed();
    
    /// @notice Thrown when swap fails or returns insufficient output
    error KipuBankV3__SwapFailed();
    
    /**
     * @notice Thrown when invalid slippage value is provided
     * @param providedBps Provided slippage
     * @param maxBps Maximum allowed
     */
    error KipuBankV3__InvalidSlippage(uint256 providedBps, uint256 maxBps);
    
    /// @notice Thrown when invalid address is provided
    error KipuBankV3__InvalidAddress();
    
    /// @notice Thrown when price feed returns stale data
    error KipuBankV3__StalePrice();
    
    /// @notice Thrown when price feed returns invalid price
    error KipuBankV3__InvalidPrice();

    /*//////////////////////////////////////////////////////////////
                                MODIFIERS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Validates amount is greater than zero
     * @param amount Amount to validate
     */
    modifier validAmount(uint256 amount) {
        if (amount == 0) revert KipuBankV3__AmountMustBeGreaterThanZero();
        _;
    }

    /**
     * @notice Validates withdrawal is within limit
     * @param amount Amount in USDC to withdraw
     */
    modifier withinWithdrawalLimit(uint256 amount) {
        if (amount > WITHDRAWAL_LIMIT_USD) {
            revert KipuBankV3__WithdrawalExceedsLimit(amount, WITHDRAWAL_LIMIT_USD);
        }
        _;
    }

    /**
     * @notice Validates user has sufficient balance
     * @param amount Amount required
     */
    modifier hasSufficientBalance(uint256 amount) {
        uint256 available = s_vaults[msg.sender].deposited;
        if (available < amount) {
            revert KipuBankV3__InsufficientBalance(amount, available);
        }
        _;
    }

    /**
     * @notice Validates user has pending withdrawal
     */
    modifier hasPendingWithdrawal() {
        if (s_vaults[msg.sender].pendingWithdrawal == 0) {
            revert KipuBankV3__NoPendingWithdrawals();
        }
        _;
    }

    /*//////////////////////////////////////////////////////////////
                            CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Initializes KipuBankV3 with Uniswap integration
     * @param withdrawalLimitUSD Maximum withdrawal in USDC (6 decimals)
     * @param bankCapUSD Maximum bank capacity in USDC (6 decimals)
     * @param ethUsdPriceFeed Chainlink ETH/USD price feed
     * @param uniswapRouter Uniswap V2 Router address
     * @param usdc USDC token address
     */
    constructor(
        uint256 withdrawalLimitUSD,
        uint256 bankCapUSD,
        address ethUsdPriceFeed,
        address uniswapRouter,
        address usdc
    ) {
        if (ethUsdPriceFeed == address(0)) revert KipuBankV3__InvalidAddress();
        if (uniswapRouter == address(0)) revert KipuBankV3__InvalidAddress();
        if (usdc == address(0)) revert KipuBankV3__InvalidAddress();

        WITHDRAWAL_LIMIT_USD = withdrawalLimitUSD;
        BANK_CAP_USD = bankCapUSD;
        ETH_USD_PRICE_FEED = AggregatorV3Interface(ethUsdPriceFeed);
        UNISWAP_ROUTER = IUniswapV2Router02(uniswapRouter);
        USDC = usdc;

        // Setup roles
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(ADMIN_ROLE, msg.sender);
        _grantRole(OPERATOR_ROLE, msg.sender);

        // Set default slippage
        s_slippageBps = DEFAULT_SLIPPAGE_BPS;
    }

    /*//////////////////////////////////////////////////////////////
                        EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Deposit ETH, swap to USDC, and credit user balance
     * @dev Swaps ETH to USDC via Uniswap V2 (ETH -> WETH -> USDC path)
     * Validates bank cap after swap execution
     */
    function depositETH() 
        external 
        payable 
        whenNotPaused 
        nonReentrant 
        validAmount(msg.value) 
    {
        // Swap ETH to USDC
        uint256 usdcReceived = _swapETHToUSDC(msg.value);

        // Check bank cap after swap
        _checkBankCap(usdcReceived);

        // Update balance
        _creditUser(msg.sender, usdcReceived);

        s_totalDeposits++;

        emit ETHDeposited(msg.sender, msg.value, usdcReceived, s_vaults[msg.sender].deposited);
    }

    /**
     * @notice Deposit USDC directly without swapping
     * @param amount Amount of USDC to deposit (6 decimals)
     * @dev Requires prior approval of USDC to this contract
     */
    function depositUSDC(uint256 amount)
        external
        whenNotPaused
        nonReentrant
        validAmount(amount)
    {
        // Check bank cap before transfer
        _checkBankCap(amount);

        // Transfer USDC from user
        IERC20(USDC).safeTransferFrom(msg.sender, address(this), amount);

        // Update balance
        _creditUser(msg.sender, amount);

        s_totalDeposits++;

        emit USDCDeposited(msg.sender, amount, s_vaults[msg.sender].deposited);
    }

    /**
     * @notice Deposit any ERC20 token, swap to USDC via Uniswap V2
     * @param token Token address to deposit
     * @param amount Amount of tokens to deposit
     * @dev Requires prior approval of token to this contract
     * Swaps token to USDC via Uniswap V2 (token -> USDC path)
     * Validates bank cap after swap execution
     */
    function depositToken(address token, uint256 amount)
        external
        whenNotPaused
        nonReentrant
        validAmount(amount)
    {
        if (token == address(0) || token == USDC) revert KipuBankV3__InvalidAddress();

        // Transfer token from user
        IERC20(token).safeTransferFrom(msg.sender, address(this), amount);

        // Swap token to USDC
        uint256 usdcReceived = _swapTokenToUSDC(token, amount);

        // Check bank cap after swap
        _checkBankCap(usdcReceived);

        // Update balance
        _creditUser(msg.sender, usdcReceived);

        s_totalDeposits++;

        emit TokenSwappedAndDeposited(msg.sender, token, amount, usdcReceived, s_vaults[msg.sender].deposited);
    }

    /**
     * @notice Request withdrawal (PULL pattern - step 1)
     * @param amount Amount of USDC to withdraw
     * @dev Moves funds from deposited to pendingWithdrawal
     * Must call claimWithdrawal() to receive the USDC
     */
    function withdraw(uint256 amount)
        external
        whenNotPaused
        nonReentrant
        validAmount(amount)
        hasSufficientBalance(amount)
        withinWithdrawalLimit(amount)
    {
        VaultBalance storage vault = s_vaults[msg.sender];

        // Update balances
        unchecked {
            vault.deposited -= amount;
            vault.pendingWithdrawal += amount;
        }

        s_totalWithdrawals++;

        emit WithdrawalRequested(msg.sender, amount, vault.deposited);
    }

    /**
     * @notice Claim pending withdrawal (PULL pattern - step 2)
     * @dev Transfers pending USDC to user
     */
    function claimWithdrawal()
        external
        whenNotPaused
        nonReentrant
        hasPendingWithdrawal
    {
        uint256 amount = s_vaults[msg.sender].pendingWithdrawal;

        // Clear pending before transfer (CEI pattern)
        s_vaults[msg.sender].pendingWithdrawal = 0;
        
        // Update total bank balance
        unchecked {
            s_totalBankBalance -= amount;
        }

        // Transfer USDC
        IERC20(USDC).safeTransfer(msg.sender, amount);

        emit WithdrawalClaimed(msg.sender, amount);
    }

    /**
     * @notice Update slippage tolerance for swaps
     * @param newSlippageBps New slippage in basis points (max 500 = 5%)
     * @dev Only callable by ADMIN_ROLE
     */
    function setSlippage(uint256 newSlippageBps)
        external
        onlyRole(ADMIN_ROLE)
    {
        if (newSlippageBps > MAX_SLIPPAGE_BPS) {
            revert KipuBankV3__InvalidSlippage(newSlippageBps, MAX_SLIPPAGE_BPS);
        }

        uint256 oldSlippage = s_slippageBps;
        s_slippageBps = newSlippageBps;

        emit SlippageUpdated(oldSlippage, newSlippageBps);
    }

    /**
     * @notice Pause contract
     * @dev Only callable by OPERATOR_ROLE
     */
    function pause() external onlyRole(OPERATOR_ROLE) {
        _pause();
    }

    /**
     * @notice Unpause contract
     * @dev Only callable by OPERATOR_ROLE
     */
    function unpause() external onlyRole(OPERATOR_ROLE) {
        _unpause();
    }

    /*//////////////////////////////////////////////////////////////
                        VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Get vault balance for a user
     * @param user User address
     * @return deposited Available USDC balance
     * @return pendingWithdrawal Pending USDC withdrawal
     */
    function getVaultBalance(address user)
        external
        view
        returns (uint256 deposited, uint256 pendingWithdrawal)
    {
        VaultBalance memory vault = s_vaults[user];
        return (vault.deposited, vault.pendingWithdrawal);
    }

    /**
     * @notice Get total bank balance in USDC
     * @return Total USDC in the bank
     */
    function getTotalBankBalance() external view returns (uint256) {
        return s_totalBankBalance;
    }

    /**
     * @notice Get current ETH price in USD
     * @return price ETH price with 8 decimals
     */
    function getETHPrice() external view returns (uint256 price) {
        (, int256 answer,, uint256 updatedAt,) = ETH_USD_PRICE_FEED.latestRoundData();
        
        if (answer <= 0) revert KipuBankV3__InvalidPrice();
        if (updatedAt < block.timestamp - PRICE_FEED_TIMEOUT) revert KipuBankV3__StalePrice();
        
        return uint256(answer);
    }

    /**
     * @notice Get total deposits counter
     */
    function getTotalDeposits() external view returns (uint256) {
        return s_totalDeposits;
    }

    /**
     * @notice Get total withdrawals counter
     */
    function getTotalWithdrawals() external view returns (uint256) {
        return s_totalWithdrawals;
    }

    /**
     * @notice Get withdrawal limit
     */
    function getWithdrawalLimit() external view returns (uint256) {
        return WITHDRAWAL_LIMIT_USD;
    }

    /**
     * @notice Get bank cap
     */
    function getBankCap() external view returns (uint256) {
        return BANK_CAP_USD;
    }

    /**
     * @notice Get current slippage tolerance
     */
    function getSlippage() external view returns (uint256) {
        return s_slippageBps;
    }

    /*//////////////////////////////////////////////////////////////
                        INTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Swap ETH to USDC via Uniswap V2
     * @param ethAmount Amount of ETH to swap
     * @return usdcReceived Amount of USDC received
     * @dev Uses WETH -> USDC path
     */
    function _swapETHToUSDC(uint256 ethAmount) private returns (uint256 usdcReceived) {
        // Calculate minimum output with slippage
        uint256 ethPriceUSD = this.getETHPrice(); // 8 decimals
        uint256 expectedUSDC = (ethAmount * ethPriceUSD) / (10 ** (ETH_DECIMALS + CHAINLINK_DECIMALS - USDC_DECIMALS));
        uint256 minUSDC = (expectedUSDC * (BPS_DENOMINATOR - s_slippageBps)) / BPS_DENOMINATOR;

        // Setup swap path: WETH -> USDC
        address[] memory path = new address[](2);
        path[0] = UNISWAP_ROUTER.WETH();
        path[1] = USDC;

        // Execute swap
        uint256[] memory amounts = UNISWAP_ROUTER.swapExactETHForTokens{value: ethAmount}(
            minUSDC,
            path,
            address(this),
            block.timestamp
        );

        usdcReceived = amounts[amounts.length - 1];
        if (usdcReceived == 0) revert KipuBankV3__SwapFailed();

        return usdcReceived;
    }

    /**
     * @notice Swap ERC20 token to USDC via Uniswap V2
     * @param token Token address to swap
     * @param amount Amount of tokens to swap
     * @return usdcReceived Amount of USDC received
     * @dev Uses direct token -> USDC path
     * Approves router to spend tokens, then clears approval after swap
     */
    function _swapTokenToUSDC(address token, uint256 amount) private returns (uint256 usdcReceived) {
        // Approve router to spend tokens
        IERC20(token).forceApprove(address(UNISWAP_ROUTER), amount);

        // Setup swap path: token -> USDC
        address[] memory path = new address[](2);
        path[0] = token;
        path[1] = USDC;

        // Calculate minimum output (use 0 for simplicity, relying on deadline)
        // In production, you'd want to get expected output from a price oracle
        uint256 minUSDC = 1; // Minimum 1 unit of USDC

        // Execute swap
        uint256[] memory amounts = UNISWAP_ROUTER.swapExactTokensForTokens(
            amount,
            minUSDC,
            path,
            address(this),
            block.timestamp
        );

        usdcReceived = amounts[amounts.length - 1];
        if (usdcReceived == 0) revert KipuBankV3__SwapFailed();

        // Clear approval
        IERC20(token).forceApprove(address(UNISWAP_ROUTER), 0);

        return usdcReceived;
    }

    /**
     * @notice Credit USDC to user's vault
     * @param user User address
     * @param amount Amount of USDC to credit
     */
    function _creditUser(address user, uint256 amount) private {
        s_vaults[user].deposited += amount;
        s_totalBankBalance += amount;
    }

    /**
     * @notice Check if deposit would exceed bank cap
     * @param depositAmount Amount to deposit
     * @dev Reverts if bank cap would be exceeded
     */
    function _checkBankCap(uint256 depositAmount) private view {
        uint256 newTotal = s_totalBankBalance + depositAmount;
        if (newTotal > BANK_CAP_USD) {
            revert KipuBankV3__DepositExceedsBankCap(newTotal, BANK_CAP_USD);
        }
    }

    /*//////////////////////////////////////////////////////////////
                        RECEIVE FUNCTION
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Reject direct ETH transfers
     * @dev Users must use depositETH() function
     */
    receive() external payable {
        revert KipuBankV3__AmountMustBeGreaterThanZero();
    }
}