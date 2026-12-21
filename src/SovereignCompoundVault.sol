// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract SovereignCompoundVault {
    address public immutable authority;
    address public immutable wallet1;
    address public immutable wallet2;
    address public immutable wallet3;

    uint256 public principalPool;
    uint256 public immutable aprBps;
    uint256 public totalCompounded;
    uint256 public cycleCount;

    event PrincipalDeposited(address indexed sender, uint256 amount, uint256 newPrincipalPool);
    event CompoundExecuted(uint256 indexed cycle, uint256 yieldGenerated, uint256 newPrincipalPool, uint256 payoutPerWallet);

    modifier onlyAuthority() {
        require(msg.sender == authority, "Not authority");
        _;
    }

    constructor(address[3] memory _wallets, uint256 _aprBps) payable {
        require(_wallets[0] != address(0) && _wallets[1] != address(0) && _wallets[2] != address(0), "Zero wallet");
        authority = msg.sender;
        wallet1 = _wallets[0];
        wallet2 = _wallets[1];
        wallet3 = _wallets[2];
        aprBps = _aprBps;
        principalPool = msg.value;
    }

    receive() external payable {
        principalPool += msg.value;
        emit PrincipalDeposited(msg.sender, msg.value, principalPool);
    }

    function compoundAndDistribute() external onlyAuthority returns (uint256 yieldGenerated, uint256 perWallet) {
        require(principalPool > 0, "Empty principal");
        yieldGenerated = (principalPool * aprBps) / 10000;
        uint256 reinvestAmount = yieldGenerated / 2;
        uint256 distributePool = yieldGenerated - reinvestAmount;
        perWallet = distributePool / 3;

        // Effects & Events before external interactions (Checks-Effects-Interactions)
        principalPool += reinvestAmount;
        totalCompounded += yieldGenerated;
        cycleCount += 1;
        emit CompoundExecuted(cycleCount, yieldGenerated, principalPool, perWallet);

        (bool ok1, ) = payable(wallet1).call{value: perWallet}("");
        (bool ok2, ) = payable(wallet2).call{value: perWallet}("");
        (bool ok3, ) = payable(wallet3).call{value: perWallet}("");
        require(ok1 && ok2 && ok3, "Transfer failed");
    }
}
