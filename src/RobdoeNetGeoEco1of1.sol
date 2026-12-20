// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title RobdoeNet.com GEO ECO System + royal.uk + XYO + 16-Satellite Witness (1-of-1 ERC-721)
contract RobdoeNetGeoEco1of1 {
    string public constant name = "RobdoeNet.com GEO ECO + royal.uk + XYO + 16-Sat Witness";
    string public constant symbol = "RBDGEO";
    string public constant rootDomain = "RobdoeNet.com";
    string public constant sovereignCrownAnchor = "royal.uk";
    string public constant geospatialOracle = "XYO";
    string public constant geoZone = "Bayside-Sydney-NSW-AU (-33.95, 151.14)";

    bytes32 public constant plenumRoot = 0xf03d78a51a574dfcc021dfb1abf55caa0e201b979db2d468d0bda652b443d021;
    bytes32 public constant xyoRoyalWitnessRoot = 0x094b8a8aaf44c77730076bcf6a2373e957c97a8c55b4f57e9ca16b6095c4efda;
    bytes32 public constant sat16WitnessRoot = 0x3accf2f9013e8a7014aec6eb6e1b7b57473b35025d3ec1a25401352fa70286c8;
    bytes32 public constant geoEcoRoot = 0xac94066f28cb17fdc77819e174d2652742af0233727600420f3c2b603556f66f;

    uint256 public constant TOKEN_ID = 1;
    uint256 public constant MAX_SUPPLY = 1;
    uint256 public constant SATELLITE_CHANNELS = 16;

    address public owner;
    address public approved;
    string private _tokenURI;
    string[] private _ecoNodes;
    bytes32[16] public satelliteWitnesses;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event Approval(address indexed owner, address indexed approved, uint256 indexed tokenId);
    event GeoSatellitePulseAnchored(uint256 indexed blockNumber, bytes32 newPlenumRoot, bytes32 newSat16Root, string note);

    constructor(
        address initialOwner,
        string memory metadataURI,
        string[] memory initialNodes,
        bytes32[16] memory initialSat16
    ) {
        require(initialOwner != address(0), "Zero address");
        owner = initialOwner;
        _tokenURI = metadataURI;
        for (uint256 i = 0; i < initialNodes.length; i++) {
            _ecoNodes.push(initialNodes[i]);
        }
        for (uint256 s = 0; s < 16; s++) {
            satelliteWitnesses[s] = initialSat16[s];
        }
        emit Transfer(address(0), initialOwner, TOKEN_ID);
    }

    function ecoNodeCount() external view returns (uint256) { return _ecoNodes.length; }
    function ecoNodeAt(uint256 index) external view returns (string memory) { return _ecoNodes[index]; }
    function satelliteWitnessAt(uint256 index) external view returns (bytes32) {
        require(index < 16, "Channel out of range");
        return satelliteWitnesses[index];
    }

    function anchorGeoSatellitePulse(
        bytes32 latestPlenumRoot,
        bytes32[16] calldata latestSat16,
        bytes32 latestSat16Root,
        string calldata note
    ) external {
        require(msg.sender == owner, "Only 1-of-1 owner");
        for (uint256 s = 0; s < 16; s++) {
            satelliteWitnesses[s] = latestSat16[s];
        }
        emit GeoSatellitePulseAnchored(block.number, latestPlenumRoot, latestSat16Root, note);
    }

    function totalSupply() external pure returns (uint256) { return MAX_SUPPLY; }
    function balanceOf(address q) external view returns (uint256) { require(q != address(0)); return q == owner ? 1 : 0; }
    function ownerOf(uint256 id) external view returns (address) { require(id == TOKEN_ID); return owner; }
    function tokenURI(uint256 id) external view returns (string memory) { require(id == TOKEN_ID); return _tokenURI; }

    function approve(address to, uint256 id) external {
        require(id == TOKEN_ID && msg.sender == owner);
        approved = to;
        emit Approval(owner, to, id);
    }
    function getApproved(uint256 id) external view returns (address) { require(id == TOKEN_ID); return approved; }

    function transferFrom(address from, address to, uint256 id) external {
        require(id == TOKEN_ID && from == owner && to != address(0));
        require(msg.sender == owner || msg.sender == approved);
        approved = address(0);
        owner = to;
        emit Transfer(from, to, id);
    }

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == 0x01ffc9a7 || interfaceId == 0x80ac58cd || interfaceId == 0x5b5e139f;
    }
}