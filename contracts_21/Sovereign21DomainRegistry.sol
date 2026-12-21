// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
contract Sovereign21DomainRegistry {
    string public constant NAME = "AiAgency101 21-Domain Self-Custody Registry";
    address public selfCustodyVault;
    address public custodyLiteRelay;
    bool public autoMintEnabled = true;
    uint256 public totalMinted;
    mapping(uint256 => address) public ownerOf;
    mapping(address => uint256) public balanceOf;

    event DomainMinted(uint256 indexed tokenId, address indexed to, string mode);

    constructor(address _selfCustody, address _custodyLite) {
        selfCustodyVault = _selfCustody;
        custodyLiteRelay = _custodyLite;
        for (uint256 i = 1; i <= 21; i++) {
            ownerOf[i] = _selfCustody;
            balanceOf[_selfCustody]++;
            totalMinted++;
            emit DomainMinted(i, _selfCustody, "GENESIS_21_SELF_CUSTODY");
        }
    }

    function autoMintNext(address recipient) external returns (uint256) {
        require(autoMintEnabled, "Auto-mint paused");
        uint256 newId = ++totalMinted;
        ownerOf[newId] = recipient;
        balanceOf[recipient]++;
        emit DomainMinted(newId, recipient, "AUTO_MINT");
        return newId;
    }
}
