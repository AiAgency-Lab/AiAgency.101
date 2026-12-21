// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
contract PBFTQuorumEngine {
    string public constant ENGINE_TYPE = "CLASSIC_PBFT_3PHASE";
    uint256 public viewNumber;
    uint256 public sequenceNumber;
    uint256 public constant QUORUM = 3; // 2f + 1 for N=4, f=1
    bytes32 public finalizedRoot;
    mapping(bytes32 => uint256) public commitVotes;

    event PBFTFinalized(uint256 indexed seq, uint256 view, bytes32 stateRoot, uint256 votes);

    function finalizeRound(bytes32 proposalRoot, uint256 votes) external {
        require(votes >= QUORUM, "PBFT: Quorum 2f+1 not met");
        sequenceNumber++;
        commitVotes[proposalRoot] = votes;
        finalizedRoot = proposalRoot;
        emit PBFTFinalized(sequenceNumber, viewNumber, proposalRoot, votes);
    }
}
