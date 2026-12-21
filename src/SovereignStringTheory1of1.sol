// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract SovereignStringTheory1of1 {
    string public name = "RobDoeNet String Theory 1-of-1";
    string public symbol = "STR1OF1";
    address public owner;
    address public tokenOwner;
    bool public minted;

    struct MotionState {
        int256 vx;
        int256 vy;
        int256 vz;
        uint256 frequencyHz;
        uint256 phaseShift;
        uint256 updatedAt;
    }

    MotionState public motion;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event MotionPulse(int256 vx, int256 vy, int256 vz, uint256 frequencyHz, uint256 phaseShift);

    modifier onlyOwner() {
        require(msg.sender == owner, "Not contract owner");
        _;
    }

    constructor(address _recipient) {
        owner = msg.sender;
        tokenOwner = _recipient;
        minted = true;
        motion = MotionState(13, 3, 72, 432, 1, block.timestamp);
        emit Transfer(address(0), _recipient, 1);
    }

    function ownerOf(uint256 tokenId) external view returns (address) {
        require(tokenId == 1 && minted, "Invalid tokenId");
        return tokenOwner;
    }

    function updateMotionVector(int256 _vx, int256 _vy, int256 _vz, uint256 _freqHz) external onlyOwner {
        uint256 newPhase = uint256(keccak256(abi.encodePacked(_vx, _vy, _vz, _freqHz, block.timestamp))) % 64;
        motion = MotionState(_vx, _vy, _vz, _freqHz, newPhase, block.timestamp);
        emit MotionPulse(_vx, _vy, _vz, _freqHz, newPhase);
    }

    function renderAsciiFrame() public view returns (string memory) {
        bytes memory chars = bytes(" .:-=+*#%@");
        bytes memory out = new bytes(11 * 49);
        uint256 idx = 0;

        for (uint256 row = 0; row < 11; row++) {
            for (uint256 col = 0; col < 48; col++) {
                uint256 wave = (
                    (row + 1) * 7 +
                    col * (motion.frequencyHz % 13 + 1) +
                    motion.phaseShift +
                    uint256(motion.vx >= 0 ? motion.vx : -motion.vx) +
                    uint256(motion.vy >= 0 ? motion.vy : -motion.vy)
                ) % 20;
                uint256 amp = wave < 10 ? wave : (19 - wave);
                out[idx++] = chars[amp];
            }
            out[idx++] = 0x0a;
        }
        return string(out);
    }
}
