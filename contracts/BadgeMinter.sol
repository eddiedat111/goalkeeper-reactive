// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ERC721 } from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import { IPayable } from "./vendor/reactive-lib-omni/src/interfaces/IPayable.sol";
import { AbstractCallback } from "./vendor/reactive-lib-omni/src/base/AbstractCallback.sol";

/// @title BadgeMinter
/// @notice Lives on Ethereum Sepolia next to GoalVault. Receives callbacks
///         from GoalKeeperReactive (via the Reactive callback proxy) and
///         mints a non-transferable achievement badge NFT to the saver who
///         just reached their goal. Authentication is two-layered: the call
///         must come through the official callback proxy AND originate from
///         the authorized reactive contract.
contract BadgeMinter is AbstractCallback, ERC721 {
    struct Achievement {
        address user;
        uint256 amount;
        uint256 awardedAt;
    }

    uint256 private _nextTokenId = 1;
    mapping(uint256 => Achievement) public achievements;
    mapping(address => uint256) public badgeCount;

    event BadgeAwarded(address indexed user, uint256 indexed tokenId, uint256 amount);

    error Soulbound();

    constructor(IPayable callbackProxy_, address callbackSender_)
        payable
        AbstractCallback(callbackProxy_, callbackSender_)
        ERC721("GoalKeeper Badge", "GKB")
    {}

    /// @notice Called by the Reactive callback proxy when a goal is reached.
    /// @param reactive_ Injected by the proxy: the reactive contract that
    ///        requested this callback.
    function awardBadge(address reactive_, address user_, uint256 amount_)
        external
        onlyServiceProvider
        onlyCallbackSender(reactive_)
    {
        uint256 tokenId = _nextTokenId++;
        achievements[tokenId] = Achievement({
            user: user_,
            amount: amount_,
            awardedAt: block.timestamp
        });
        badgeCount[user_] += 1;
        _mint(user_, tokenId);
        emit BadgeAwarded(user_, tokenId, amount_);
    }

    /// @notice Badges are soulbound achievements, not tradable assets.
    function _update(address to, uint256 tokenId, address auth)
        internal
        override
        returns (address)
    {
        address from = _ownerOf(tokenId);
        if (from != address(0) && to != address(0)) revert Soulbound();
        return super._update(to, tokenId, auth);
    }

    function tokenURI(uint256 tokenId_) public view override returns (string memory) {
        Achievement storage a = achievements[tokenId_];
        require(a.user != address(0), "nonexistent token");
        return string(
            abi.encodePacked(
                "data:application/json;utf8,",
                '{"name":"GoalKeeper Badge #',
                _toString(tokenId_),
                '","description":"Awarded automatically by Reactive Network when a savings goal was reached on GoalVault. No bots, no manual claim.",',
                '"attributes":[{"trait_type":"Amount saved (wei)","value":"',
                _toString(a.amount),
                '"},{"trait_type":"Awarded at","value":"',
                _toString(a.awardedAt),
                '"}]}'
            )
        );
    }

    function _toString(uint256 value_) internal pure returns (string memory) {
        if (value_ == 0) return "0";
        uint256 temp = value_;
        uint256 digits;
        while (temp != 0) {
            digits++;
            temp /= 10;
        }
        bytes memory buffer = new bytes(digits);
        while (value_ != 0) {
            digits--;
            buffer[digits] = bytes1(uint8(48 + (value_ % 10)));
            value_ /= 10;
        }
        return string(buffer);
    }

    /// @notice Settles outstanding debt from this contract's own balance.
    function coverDebt() external {
        _coverDebt();
    }
}
