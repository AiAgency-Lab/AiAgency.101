// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract RobdoeNetGeoEcoAnchor {
    address public owner;

    struct AnchorRecord {
        bytes32 rootHash;
        uint256 fundedWei;
        uint256 timestamp;
        uint256 height;
    }

    mapping(string => AnchorRecord[]) private _history;

    event Anchored(string indexed subject, uint256 indexed height, bytes32 rootHash, uint256 fundedWei);

    constructor() {
        owner = msg.sender;
    }

    function anchorAndFund(string calldata subject, bytes32 rootHash) external payable {
        require(msg.sender == owner, "NOT_OWNER");
        uint256 h = _history[subject].length;
        _history[subject].push(AnchorRecord({
            rootHash: rootHash,
            fundedWei: msg.value,
            timestamp: block.timestamp,
            height: h
        }));
        emit Anchored(subject, h, rootHash, msg.value);
    }

    function latestAnchor(string calldata subject) external view returns (AnchorRecord memory) {
        uint256 len = _history[subject].length;
        require(len > 0, "NO_ANCHORS");
        return _history[subject][len - 1];
    }

    function anchorCount(string calldata subject) external view returns (uint256) {
        return _history[subject].length;
    }
}