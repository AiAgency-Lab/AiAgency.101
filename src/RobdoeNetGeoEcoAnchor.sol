// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract RobdoeNetGeoEcoAnchor {
    address public immutable owner;
    mapping(bytes32 => bytes32) public genesisBySubject;
    mapping(bytes32 => address) public minterBySubject;

    event GeoEcoAnchored(
        string subject,
        bytes32 indexed subjectHash,
        bytes32 indexed blockHash,
        address indexed minter,
        uint256 fundedWei
    );

    error AlreadyAnchored(bytes32 subjectHash);
    error NotOwner();

    constructor() {
        owner = msg.sender;
    }

    function anchorAndFund(string calldata subject, bytes32 blockHash) external payable {
        if (msg.sender != owner) revert NotOwner();
        bytes32 key = keccak256(bytes(subject));
        if (genesisBySubject[key] != bytes32(0)) revert AlreadyAnchored(key);

        genesisBySubject[key] = blockHash;
        minterBySubject[key] = msg.sender;

        emit GeoEcoAnchored(subject, key, blockHash, msg.sender, msg.value);
    }

    function treasuryBalance() external view returns (uint256) {
        return address(this).balance;
    }
}