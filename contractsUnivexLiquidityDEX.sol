// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

interface IERC20Token {
    function transfer(address to, uint256 value) external returns (bool);
    function transferFrom(address from, address to, uint256 value) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
    function decimals() external view returns (uint8);
}

contract UnivexLiquidityDEX {
    address public owner;
    uint256 public constant FEE_BPS = 30; // 0.30%
    uint256 public constant BPS_DENOMINATOR = 10000;
    uint256 public constant PRICE_PRECISION = 1e18;

    uint256 private _locked = 1;

    struct Pool {
        address tokenA;
        address tokenB;
        uint256 reserveA;
        uint256 reserveB;
        uint256 totalShares;
        bool exists;
    }

    mapping(bytes32 => Pool) public pools;
    mapping(bytes32 => mapping(address => uint256)) public sharesOf;
    bytes32[] public poolIds;

    event PoolCreated(bytes32 indexed poolId, address indexed tokenA, address indexed tokenB);
    event LiquidityAdded(bytes32 indexed poolId, address indexed provider, uint256 amountA, uint256 amountB, uint256 shares);
    event LiquidityRemoved(bytes32 indexed poolId, address indexed provider, uint256 amountA, uint256 amountB, uint256 shares);
    event SwapExecuted(bytes32 indexed poolId, address indexed trader, address tokenIn, address tokenOut, uint256 amountIn, uint256 amountOut);

    modifier nonReentrant() {
        require(_locked == 1, "Reentrant call");
        _locked = 2;
        _;
        _locked = 1;
    }

    constructor() {
        owner = msg.sender;
    }

    function totalPools() external view returns (uint256) {
        return poolIds.length;
    }

    function getPoolId(address t1, address t2) public pure returns (bytes32) {
        (address a, address b) = t1 < t2 ? (t1, t2) : (t2, t1);
        return keccak256(abi.encodePacked(a, b));
    }

    function _sort(address t1, address t2) internal pure returns (address a, address b) {
        require(t1 != t2 && t1 != address(0) && t2 != address(0), "Invalid tokens");
        return t1 < t2 ? (t1, t2) : (t2, t1);
    }

    function addLiquidity(
        address token1,
        address token2,
        uint256 amount1,
        uint256 amount2
    ) external nonReentrant returns (uint256 shares) {
        require(amount1 > 0 && amount2 > 0, "Zero amount");
        (address a, address b) = _sort(token1, token2);
        (uint256 amtA, uint256 amtB) = token1 == a ? (amount1, amount2) : (amount2, amount1);

        bytes32 poolId = getPoolId(a, b);
        Pool storage p = pools[poolId];

        if (!p.exists) {
            p.tokenA = a;
            p.tokenB = b;
            p.exists = true;
            poolIds.push(poolId);
            emit PoolCreated(poolId, a, b);
        }

        require(IERC20Token(a).transferFrom(msg.sender, address(this), amtA), "TokenA pull failed");
        require(IERC20Token(b).transferFrom(msg.sender, address(this), amtB), "TokenB pull failed");

        if (p.totalShares == 0) {
            shares = _sqrt(amtA * amtB);
        } else {
            uint256 sA = (amtA * p.totalShares) / p.reserveA;
            uint256 sB = (amtB * p.totalShares) / p.reserveB;
            shares = sA < sB ? sA : sB;
        }
        require(shares > 0, "Zero shares");

        p.reserveA += amtA;
        p.reserveB += amtB;
        p.totalShares += shares;
        sharesOf[poolId][msg.sender] += shares;

        emit LiquidityAdded(poolId, msg.sender, amtA, amtB, shares);
    }

    function removeLiquidity(
        address token1,
        address token2,
        uint256 shares
    ) external nonReentrant returns (uint256 amt1, uint256 amt2) {
        require(shares > 0, "Zero shares");
        (address a, address b) = _sort(token1, token2);
        bytes32 poolId = getPoolId(a, b);
        Pool storage p = pools[poolId];
        require(p.exists && sharesOf[poolId][msg.sender] >= shares, "Not enough shares");

        uint256 amtA = (shares * p.reserveA) / p.totalShares;
        uint256 amtB = (shares * p.reserveB) / p.totalShares;

        sharesOf[poolId][msg.sender] -= shares;
        p.totalShares -= shares;
        p.reserveA -= amtA;
        p.reserveB -= amtB;

        require(IERC20Token(a).transfer(msg.sender, amtA), "TokenA send failed");
        require(IERC20Token(b).transfer(msg.sender, amtB), "TokenB send failed");

        (amt1, amt2) = token1 == a ? (amtA, amtB) : (amtB, amtA);
        emit LiquidityRemoved(poolId, msg.sender, amtA, amtB, shares);
    }

    function swap(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        uint256 minAmountOut
    ) external nonReentrant returns (uint256 amountOut) {
        require(amountIn > 0, "Zero input");
        (address a, address b) = _sort(tokenIn, tokenOut);
        bytes32 poolId = getPoolId(a, b);
        Pool storage p = pools[poolId];
        require(p.exists, "Pool missing");

        bool aToB = (tokenIn == a);
        (uint256 resIn, uint256 resOut) = aToB ? (p.reserveA, p.reserveB) : (p.reserveB, p.reserveA);

        amountOut = getAmountOut(amountIn, resIn, resOut);
        require(amountOut >= minAmountOut && amountOut < resOut, "Slippage/Liquidity limit");

        require(IERC20Token(tokenIn).transferFrom(msg.sender, address(this), amountIn), "Input transfer failed");
        require(IERC20Token(tokenOut).transfer(msg.sender, amountOut), "Output transfer failed");

        if (aToB) {
            p.reserveA += amountIn;
            p.reserveB -= amountOut;
        } else {
            p.reserveB += amountIn;
            p.reserveA -= amountOut;
        }

        emit SwapExecuted(poolId, msg.sender, tokenIn, tokenOut, amountIn, amountOut);
    }

    function getAmountOut(uint256 amountIn, uint256 reserveIn, uint256 reserveOut) public pure returns (uint256) {
        require(amountIn > 0 && reserveIn > 0 && reserveOut > 0, "Invalid reserves");
        uint256 inAfterFee = amountIn * (BPS_DENOMINATOR - FEE_BPS);
        return (inAfterFee * reserveOut) / ((reserveIn * BPS_DENOMINATOR) + inAfterFee);
    }

    function quoteSwap(address tokenIn, address tokenOut, uint256 amountIn) external view returns (uint256 amountOut) {
        (address a, address b) = _sort(tokenIn, tokenOut);
        Pool storage p = pools[getPoolId(a, b)];
        require(p.exists, "Pool missing");
        (uint256 resIn, uint256 resOut) = (tokenIn == a) ? (p.reserveA, p.reserveB) : (p.reserveB, p.reserveA);
        return getAmountOut(amountIn, resIn, resOut);
    }

    /**
     * @notice Returns price of 1 unit of token1 expressed in token2, scaled by 1e18
     * Example: if 1 UVX = $0.0046 USDT, returns ~4600000000000000 (0.0046 * 1e18)
     */
    function getPriceToken1InToken2(address token1, address token2) external view returns (uint256 priceScaled1e18) {
        (uint256 res1, uint256 res2, ) = getReserves(token1, token2);
        require(res1 > 0 && res2 > 0, "Empty pool");

        uint8 dec1 = IERC20Token(token1).decimals();
        uint8 dec2 = IERC20Token(token2).decimals();

        uint256 adj1 = res1 * (10 ** uint256(dec2));
        uint256 adj2 = res2 * (10 ** uint256(dec1));

        return (adj2 * PRICE_PRECISION) / adj1;
    }

    function getReserves(address token1, address token2) public view returns (uint256 reserve1, uint256 reserve2, uint256 totalShares) {
        (address a, address b) = _sort(token1, token2);
        Pool storage p = pools[getPoolId(a, b)];
        (reserve1, reserve2) = token1 == a ? (p.reserveA, p.reserveB) : (p.reserveB, p.reserveA);
        totalShares = p.totalShares;
    }

    function _sqrt(uint256 y) internal pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }
}
