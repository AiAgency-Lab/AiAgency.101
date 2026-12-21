// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/token/ERC1155/ERC1155.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract RobdoeToken is ERC20, Ownable {
    constructor(address initialOwner, uint256 initialSupply)
        ERC20("RobdoeNet Token", "RBDN")
        Ownable(initialOwner)
    {
        _mint(initialOwner, initialSupply);
    }

    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
    }
}

contract RobdoeTriAnchorSeal is ERC721URIStorage, Ownable {
    uint256 public nextTokenId = 1;

    struct SealProof {
        bytes32 triMerkleRoot;
        bytes32 ledgerEntryHash;
        uint256 btcHeight;
        uint256 utcEpochSec;
    }

    mapping(uint256 => SealProof) public seals;

    constructor(address initialOwner)
        ERC721("RobdoeNet Tri-Anchor Seal", "RBDN-SEAL")
        Ownable(initialOwner)
    {}

    function mintSeal(
        address to,
        bytes32 triMerkleRoot,
        bytes32 ledgerEntryHash,
        uint256 btcHeight,
        uint256 utcEpochSec,
        string calldata tokenUri
    ) external onlyOwner returns (uint256 tokenId) {
        tokenId = nextTokenId++;
        _safeMint(to, tokenId);
        _setTokenURI(tokenId, tokenUri);
        seals[tokenId] = SealProof({
            triMerkleRoot: triMerkleRoot,
            ledgerEntryHash: ledgerEntryHash,
            btcHeight: btcHeight,
            utcEpochSec: utcEpochSec
        });
    }
}

contract RobdoeEcoGeo1155 is ERC1155, Ownable {
    struct GeoBatchMeta {
        bytes32 geoCellHash;
        bytes32 auditChainTip;
        string regime;
    }

    mapping(uint256 => GeoBatchMeta) public batchMeta;

    constructor(address initialOwner, string memory baseUri)
        ERC1155(baseUri)
        Ownable(initialOwner)
    {}

    function mintGeoBatch(
        address to,
        uint256 id,
        uint256 amount,
        bytes32 geoCellHash,
        bytes32 auditChainTip,
        string calldata regime,
        bytes calldata data
    ) external onlyOwner {
        _mint(to, id, amount, data);
        batchMeta[id] = GeoBatchMeta({
            geoCellHash: geoCellHash,
            auditChainTip: auditChainTip,
            regime: regime
        });
    }
}
