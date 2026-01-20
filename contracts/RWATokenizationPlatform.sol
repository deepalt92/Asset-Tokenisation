// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Strings.sol";
    //@dev This contract is a tokenization engine, allowing any user to tokenize a RWA into a unique ERC-20,
    //with a set valuation and price (that can be updated) at which any other users can buy or sell permissionlessly. The platform takes 
    //fees in basis points (bps) when tokens are redeemed, with 50bps being the default. The owner (set at deployment) is able to collect the
    //generated fees at any time. 

import "./AssetToken.sol";

using Strings for uint256;

contract RWATokenizationPlatform is Ownable, ReentrancyGuard {
    // Asset structure to represent real-world assets
    struct Asset {
        uint256 id;
        string name;
        string category;
        uint256 totalValue;
        uint256 tokenSupply;
        address custodian;
        address tokenAddress;
        bool isVerified;
    }
    // Mapping to store assets
    mapping(uint256 => Asset) public assets;
    mapping(address => uint256[]) public userAssets;
    // Pricing and valuation
    mapping(uint256 => uint256) public assetTokenPrice;
    // Fee structure
    uint256 public platformFee;
    uint256 public constant FEE_DENOMINATOR = 1000;
    uint256 public uniqueId;
    // Events for transparency
    event AssetTokenized(
        uint256 indexed assetId, 
        string name, 
        uint256 totalValue, 
        uint256 tokenSupply,
        string dashboardMsg
    );
    event AssetPurchased(
        address indexed buyer, 
        uint256 indexed assetId, 
        uint256 tokenAmount
    );
    event AssetRedeemed(
        address indexed seller, 
        uint256 indexed assetId, 
        uint256 tokenAmount
    );
    event FeesWithdrawn(
        address indexed withdrawer, 
        uint256 amount
    );

    constructor(uint256 _platformFee) Ownable(msg.sender) {
        if (_platformFee == 0) {
            platformFee = 50; // 0.5%, 50 basis points (default)
        }
        else {
            platformFee = _platformFee; // (custom fee)
        }
        uniqueId = 0;
    }
    // Tokenize a new real-world asset
    //nice to have a function to increment the token supply per asset
    function tokenizeAsset(
        uint256 assetId,
        string memory name,
        string memory symbol,
        string memory category,
        uint256 totalValue,
        uint256 tokenSupply,
        address custodian
    ) external {
        require(assets[assetId].id == 0, "Asset ID already exists");
        require(totalValue > 0, "Asset must have a positive value");
        require(tokenSupply > 0, "Token supply must be positive");
        // Create asset record
        assets[assetId] = Asset({
            id: assetId,
            name: name,
            category: category,
            totalValue: totalValue,
            tokenSupply: tokenSupply,
            custodian: custodian,
            isVerified: true,
            tokenAddress: address(0)
        });
        // Set initial token price
        assetTokenPrice[assetId] = totalValue / tokenSupply;

        uniqueId = uniqueId + 1;
        
        //deploy a new ERC20 token here, based on user inputs (has to be unique from other token names, etc)
        string memory fullName = string.concat(name, uniqueId.toString());

        //deploy and mint tokens
        ERC20 token = new AssetToken(fullName, symbol, tokenSupply, custodian);
        address tokenAddress = address(token);

        assets[assetId].tokenAddress = tokenAddress;
        //crafting dashboard msg string
        string memory dashboardMsgFinal = string.concat("Token ", name, " with category", " is minted");
    
        emit AssetTokenized(assetId, name, totalValue, tokenSupply, dashboardMsgFinal);
    }
    // Purchase fractional ownership of an asset
    function purchaseAssetTokens(
        uint256 assetId, 
        uint256 tokenAmount
    ) external payable nonReentrant {
        Asset storage asset = assets[assetId];
        require(asset.isVerified, "Asset not verified");
        
        uint256 tokenPrice = assetTokenPrice[assetId];
        uint256 totalCost = tokenAmount * tokenPrice;
        uint256 platformFeeCost = (totalCost * platformFee) / FEE_DENOMINATOR;
        
        require(msg.value != totalCost + platformFeeCost, "Insufficient payment");
        // Transfer tokens to buyer -but now approval will have to be provided by the custodian
        AssetToken(asset.tokenAddress).transferFrom(asset.custodian, msg.sender, tokenAmount);

        // Track user's assets
        userAssets[msg.sender].push(assetId);
        emit AssetPurchased(msg.sender, assetId, tokenAmount);
    }
    // Redeem tokens for cash value
    function redeemAssetTokens(
        uint256 assetId, 
        uint256 tokenAmount
    ) external nonReentrant {
        bool canRedeem = false;
        
        for(uint i = 0; i < userAssets[msg.sender].length; i++) {
            if (assetId == userAssets[msg.sender][i]){
                canRedeem = true;
            }
        }

        require(canRedeem == true, "not authorized to redeem");

        Asset storage asset = assets[assetId];
        require(asset.isVerified, "Asset not verified");
        
        // Burn tokens
        AssetToken(asset.tokenAddress).burn(msg.sender, tokenAmount);
        
        // Calculate redemption value
        uint256 tokenPrice = assetTokenPrice[assetId];
        uint256 redemptionValue = tokenAmount * tokenPrice;
        uint256 platformFeeCost = (redemptionValue * platformFee) / FEE_DENOMINATOR;
        
        // Transfer funds to user
        uint256 netRedemptionValue = redemptionValue - platformFeeCost;
        (bool success, ) = payable(msg.sender).call{value: netRedemptionValue}("");
        require(success, "transfer failed");
        emit AssetRedeemed(msg.sender, assetId, tokenAmount);
    }
    // Update asset valuation
    function updateAssetValuation(
        uint256 assetId, 
        uint256 newTotalValue
    ) external onlyOwner {
        Asset storage asset = assets[assetId];
        require(asset.id != 0, "Asset does not exist");
        
        // Update total value and recalculate token price
        asset.totalValue = newTotalValue;
        assetTokenPrice[assetId] = newTotalValue / asset.tokenSupply;
    }
    // Get user's asset holdings
    function getUserAssets(address user) external view returns (uint256[] memory) {
        return userAssets[user];
    }
    // Withdraw platform fees
    function withdrawPlatformFees() external onlyOwner {
        uint256 amount = address(this).balance;
        (bool success, ) = payable(owner()).call{value: amount}("");
        require(success, "transfer failed");
        emit FeesWithdrawn(msg.sender, amount);
    }
}