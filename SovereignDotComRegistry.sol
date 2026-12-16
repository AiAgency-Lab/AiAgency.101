// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract SovereignDotComRegistry {
    string public constant name = "Sovereign 1-of-1 .COM Blockchain Registry";
    string public constant symbol = "COM1OF1";
    address public registrarAdmin;
    uint256 public totalRegistered;

    struct DomainRecord {
        string fqdn;
        string dnsTarget;
        uint256 mintedAt;
        bool exists;
    }

    mapping(uint256 => address) public ownerOf;
    mapping(address => uint256) public balanceOf;
    mapping(uint256 => DomainRecord) public records;

    event DotComRegistered(uint256 indexed tokenId, string fqdn, address indexed owner, string dnsTarget);
    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);

    constructor() {
        registrarAdmin = msg.sender;
    }

    function computeTokenId(string memory fqdn) public pure returns (uint256) {
        return uint256(keccak256(abi.encodePacked(fqdn)));
    }

    function registerDotCom(string calldata fqdn, address to, string calldata dnsTarget) external returns (uint256) {
        require(msg.sender == registrarAdmin, "Only registrar admin");
        require(to != address(0), "Zero address");
        uint256 tokenId = computeTokenId(fqdn);
        require(!records[tokenId].exists, "1-of-1 .com domain already registered");

        ownerOf[tokenId] = to;
        balanceOf[to]++;
        totalRegistered++;
        records[tokenId] = DomainRecord({
            fqdn: fqdn,
            dnsTarget: dnsTarget,
            mintedAt: block.timestamp,
            exists: true
        });

        emit DotComRegistered(tokenId, fqdn, to, dnsTarget);
        emit Transfer(address(0), to, tokenId);
        return tokenId;
    }
}
