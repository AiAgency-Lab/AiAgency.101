// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
contract Sovereign5DAsciiBirdNFT {
    string public constant name = "ROBDOE 5D Motion ASCII Hand Signal";
    string public constant symbol = "R5DBIRD";
    uint256 public totalSupply;
    mapping(uint256 => address) public ownerOf;
    mapping(address => uint256) public balanceOf;
    mapping(uint256 => bytes32) public tokenArtMerkleRoot;
    mapping(uint256 => string) public tokenVector5D;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event Minted5DAscii(uint256 indexed tokenId, address indexed owner, bytes32 artRoot, string vector5D);

    function mint5DArt(address to, bytes32 artRoot, string calldata vector5D) external returns (uint256) {
        uint256 tokenId = ++totalSupply;
        ownerOf[tokenId] = to;
        balanceOf[to]++;
        tokenArtMerkleRoot[tokenId] = artRoot;
        tokenVector5D[tokenId] = vector5D;
        emit Transfer(address(0), to, tokenId);
        emit Minted5DAscii(tokenId, to, artRoot, vector5D);
        return tokenId;
    }
}
