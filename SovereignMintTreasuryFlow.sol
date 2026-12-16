// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract SovereignMintTreasuryFlow {
    string public constant name = "Sovereign 3-Flow Mint & Treasury";
    string public constant symbol = "SOVFLOW";
    address payable public treasury;
    uint256 public constant MINT_PRICE = 0.08 ether;
    uint256 public constant TREASURY_PROCEEDS = 0.076 ether; // 95% proceeds split

    mapping(uint256 => address) public ownerOf;
    mapping(address => uint256) public balanceOf;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event TreasuryProceedsRouted(uint256 indexed tokenId, address indexed treasury, uint256 amount);

    constructor(address payable _treasury) {
        treasury = _treasury;
    }

    function mintWithProceedsSplit(address to, uint256 tokenId) external payable {
        require(msg.value == MINT_PRICE, "Must send exact 0.08 ETH");
        require(ownerOf[tokenId] == address(0), "Token already minted");

        // Flow 2: Mint 1 NFT (#4821)
        ownerOf[tokenId] = to;
        balanceOf[to] += 1;
        emit Transfer(address(0), to, tokenId);

        // Flow 3: Route 0.076 ETH proceeds to Treasury
        (bool sent, ) = treasury.call{value: TREASURY_PROCEEDS}("");
        require(sent, "Treasury transfer failed");
        emit TreasuryProceedsRouted(tokenId, treasury, TREASURY_PROCEEDS);
    }
}
