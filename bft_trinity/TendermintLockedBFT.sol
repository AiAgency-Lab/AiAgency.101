// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
contract TendermintLockedBFT {
    string public constant ENGINE_TYPE = "TENDERMINT_LOCKED_ROUND_BFT";
    uint256 public height;
    int256 public lockedRound = -1;
    bytes32 public lockedValue;
    bytes32 public lastCommitHash;

    event TendermintCommit(uint256 indexed height, uint256 round, bytes32 polkaHash);

    function commitHeight(uint256 round, bytes32 polkaHash) external {
        height++;
        lockedRound = int256(round);
        lockedValue = polkaHash;
        lastCommitHash = keccak256(abi.encodePacked(height, round, polkaHash));
        emit TendermintCommit(height, round, polkaHash);
    }
}
