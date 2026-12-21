// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
contract HotStuffChainedBFT {
    string public constant ENGINE_TYPE = "HOTSTUFF_3CHAIN_PIPELINED_BFT";
    uint256 public qcDepth;
    bytes32 public genericQC;
    bytes32 public lockedQC;
    bytes32 public decidedQC;

    event HotStuffDecide(uint256 indexed depth, bytes32 parentQC, bytes32 decidedRoot);

    function advancePipeline(bytes32 newDigest) external {
        decidedQC = lockedQC;
        lockedQC  = genericQC;
        genericQC = keccak256(abi.encodePacked(genericQC, newDigest, ++qcDepth));
        emit HotStuffDecide(qcDepth, lockedQC, genericQC);
    }
}
