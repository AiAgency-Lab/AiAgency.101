// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract SovereignDomainERC721 {
    string public name = "Sovereign Continuum Domain";
    string public symbol = "SCD";
    uint256 public nextTokenId = 1;
    address public owner;

    mapping(uint256 => address) private _owners;
    mapping(address => uint256) private _balances;
    mapping(uint256 => string) private _tokenURIs;
    mapping(uint256 => bytes32) public tokenStateHashes;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event SovereignMinted(address indexed to, uint256 indexed tokenId, bytes32 indexed stateHash, string metadata);

    constructor() {
        owner = msg.sender;
    }

    function balanceOf(address account) external view returns (uint256) {
        require(account != address(0), "Zero address");
        return _balances[account];
    }

    function ownerOf(uint256 tokenId) external view returns (address) {
        address tokenOwner = _owners[tokenId];
        require(tokenOwner != address(0), "Nonexistent token");
        return tokenOwner;
    }

    function tokenURI(uint256 tokenId) external view returns (string memory) {
        require(_owners[tokenId] != address(0), "Nonexistent token");
        return _tokenURIs[tokenId];
    }

    function mintAttestation(address to, bytes32 stateHash, string calldata metadata) external returns (uint256) {
        require(msg.sender == owner, "Not authority");
        require(to != address(0), "Zero address");

        uint256 tokenId = nextTokenId++;
        _owners[tokenId] = to;
        _balances[to] += 1;
        _tokenURIs[tokenId] = metadata;
        tokenStateHashes[tokenId] = stateHash;

        emit Transfer(address(0), to, tokenId);
        emit SovereignMinted(to, tokenId, stateHash, metadata);
        return tokenId;
    }
}
