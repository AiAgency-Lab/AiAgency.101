// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/** @title DiamondHutOracleNFT - Sovereign 3-Engine + XYO + Order-4 B-Tree Seal */
contract DiamondHutOracleNFT {
    string public name = "Diamond Hut Sovereign Oracle";
    string public symbol = "DHUT";
    address public immutable sovereignOwner;
    uint256 public totalSupply;

    struct OracleSeal {
        bytes32 btreeRoot;
        bytes32 xyoWitnessHash;
        string gitCommit;
        string tokenURI;
        uint256 timestamp;
    }

    mapping(uint256 => address) public ownerOf;
    mapping(address => uint256) public balanceOf;
    mapping(uint256 => OracleSeal) public seals;

    event SealMinted(uint256 indexed tokenId, address indexed to, bytes32 btreeRoot, bytes32 xyoWitnessHash, string gitCommit);

    constructor(address _sovereignOwner) {
        sovereignOwner = _sovereignOwner;
    }

    function mintSeal(address to, bytes32 btreeRoot, bytes32 xyoWitnessHash, string calldata gitCommit, string calldata dataUri) external returns (uint256 tokenId) {
        require(msg.sender == sovereignOwner, "ONLY_SOVEREIGN_ORACLE");
        tokenId = ++totalSupply;
        ownerOf[tokenId] = to;
        balanceOf[to] += 1;
        seals[tokenId] = OracleSeal(btreeRoot, xyoWitnessHash, gitCommit, dataUri, block.timestamp);
        emit SealMinted(tokenId, to, btreeRoot, xyoWitnessHash, gitCommit);
    }

    function tokenURI(uint256 tokenId) external view returns (string memory) {
        require(ownerOf[tokenId] != address(0), "NONEXISTENT_TOKEN");
        return seals[tokenId].tokenURI;
    }

    function verifyBTreeNode(bytes32[] calldata siblings, uint8 depthPrefix, bytes32 expectedParent) external pure returns (bool) {
        return keccak256(abi.encodePacked("BTREE-NODE-D", depthPrefix, siblings)) == expectedParent;
    }
}
