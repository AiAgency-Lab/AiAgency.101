# pragma version ^0.4.0
# @title Sovereign BFT 3-Engine Merkle Root Oracle (ROBDOE PTY TLD)
# @author Robert Doe (aiagency101.xyo)

event BftRootAnchored:
    root: indexed(bytes32)
    quorumCount: uint256
    timestamp: uint256
    anchorTag: String[64]

owner: public(address)
latestBftRoot: public(bytes32)
latestQuorum: public(uint256)
rootTimestamp: public(HashMap[bytes32, uint256])
rootQuorum: public(HashMap[bytes32, uint256])

@deploy
def __init__(_initialRoot: bytes32, _quorumCount: uint256):
    assert _quorumCount >= 2, "BFT quorum requires >= 2/3 engines"
    self.owner = msg.sender
    self.latestBftRoot = _initialRoot
    self.latestQuorum = _quorumCount
    self.rootTimestamp[_initialRoot] = block.timestamp
    self.rootQuorum[_initialRoot] = _quorumCount
    log BftRootAnchored(root=_initialRoot, quorumCount=_quorumCount, timestamp=block.timestamp, anchorTag="GENESIS_BFT_3_OF_3")

@external
def anchorBftRoot(_newRoot: bytes32, _quorumCount: uint256, _tag: String[64]):
    assert msg.sender == self.owner, "Only sovereign owner"
    assert _quorumCount >= 2, "BFT quorum requires >= 2/3 engines"
    self.latestBftRoot = _newRoot
    self.latestQuorum = _quorumCount
    self.rootTimestamp[_newRoot] = block.timestamp
    self.rootQuorum[_newRoot] = _quorumCount
    log BftRootAnchored(root=_newRoot, quorumCount=_quorumCount, timestamp=block.timestamp, anchorTag=_tag)

@view
@external
def verifyRoot(_root: bytes32) -> bool:
    return self.rootQuorum[_root] >= 2
