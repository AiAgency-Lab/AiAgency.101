// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/token/ERC1155/ERC1155.sol";
import "@openzeppelin/contracts/access/AccessControl.sol";

/** @title RobdoeNetEcoGeoToken - ERC-20 Utility & Spatial Credit Token */
contract RobdoeNetEcoGeoToken is ERC20, AccessControl {
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    constructor(address primaryVault, address liteSigner) ERC20("RobdoeNet EcoGeo", "ECOGEO") {
        _grantRole(DEFAULT_ADMIN_ROLE, primaryVault);
        _grantRole(MINTER_ROLE, primaryVault);
        _grantRole(MINTER_ROLE, liteSigner);
        _mint(primaryVault, 100_000_000 * 10 ** decimals());
    }
    function mint(address to, uint256 amount) external onlyRole(MINTER_ROLE) { _mint(to, amount); }
}

/** @title RobdoeNetSovereign721 - 1-of-1 Domain & Geo-Parcel NFTs */
contract RobdoeNetSovereign721 is ERC721URIStorage, AccessControl {
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    struct GeoRecord { string domain; string geoCoords; bytes32 btreeRoot; string ipfsCid; }
    mapping(uint256 => GeoRecord) public geoRecords;
    constructor(address primaryVault, address liteSigner) ERC721("RobdoeNet Sovereign 1of1", "RN721") {
        _grantRole(DEFAULT_ADMIN_ROLE, primaryVault);
        _grantRole(MINTER_ROLE, primaryVault);
        _grantRole(MINTER_ROLE, liteSigner);
    }
    function mintDomain1of1(address to, uint256 tokenId, string calldata domain, string calldata geoCoords, bytes32 btreeRoot, string calldata ipfsCid, string calldata uri) external onlyRole(MINTER_ROLE) {
        _safeMint(to, tokenId);
        _setTokenURI(tokenId, uri);
        geoRecords[tokenId] = GeoRecord(domain, geoCoords, btreeRoot, ipfsCid);
    }
    function supportsInterface(bytes4 interfaceId) public view override(ERC721URIStorage, AccessControl) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}

/** @title RobdoeNetEcoGeo1155 - Multi-Token Infrastructure & Spatial Licenses */
contract RobdoeNetEcoGeo1155 is ERC1155, AccessControl {
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    uint256 public constant GEO_NODE_LICENSE = 1;
    uint256 public constant IPFS_PIN_SHARD   = 2;
    uint256 public constant XYO_RELAY_PASS   = 3;
    mapping(uint256 => bytes32) public classBTreeAnchor;
    constructor(address primaryVault, address liteSigner, string memory baseUri) ERC1155(baseUri) {
        _grantRole(DEFAULT_ADMIN_ROLE, primaryVault);
        _grantRole(MINTER_ROLE, primaryVault);
        _grantRole(MINTER_ROLE, liteSigner);
    }
    function mintBatchModules(address to, uint256[] calldata ids, uint256[] calldata amounts, bytes32 btreeRoot) external onlyRole(MINTER_ROLE) {
        _mintBatch(to, ids, amounts, "");
        for (uint256 i = 0; i < ids.length; i++) { classBTreeAnchor[ids[i]] = btreeRoot; }
    }
    function supportsInterface(bytes4 interfaceId) public view override(ERC1155, AccessControl) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}
