// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import "forge-std/Script.sol";
import "../RobdoeNetEcoGeoSystem.sol";

contract DeployRobdoeNet is Script {
    function run() external {
        address primary   = 0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018;
        address secondary = 0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD;
        address lite      = 0x1AE2AF702063d304F8EBAC2153c91D79c62E381c;
        bytes32 btreeRoot = vm.envBytes32("BTREE_ROOT"); bytes32 atmHash = vm.envBytes32("ATM_HASH");
        string memory cid = vm.envString("IPFS_CID");

        vm.startBroadcast();
        RobdoeNetEcoGeoToken erc20   = new RobdoeNetEcoGeoToken(primary, secondary, lite);
        RobdoeNetSovereign721 erc721 = new RobdoeNetSovereign721(primary, lite);
        RobdoeNetEcoGeo1155 erc1155  = new RobdoeNetEcoGeo1155(primary, lite, string(abi.encodePacked("ipfs://", cid, "/{id}.json")));

        // Full 256-Bit EIP-137 Namehash Token IDs
        erc721.mintDomain1of1(lite,      0xec4d5d6d000000000000000000000000000000000000000000000000002daf33, "aiagency101.xyo", "151.0990,-33.7047", btreeRoot, cid, string(abi.encodePacked("ipfs://", cid, "/aiagency101.xyo.json")));
        erc721.mintDomain1of1(primary,   0x1c892c12e9d872665895b91a87e4d12d784523839a401800c7742e5746d8da04, "robdoenet.com",   "151.0990,-33.7047", btreeRoot, cid, string(abi.encodePacked("ipfs://", cid, "/robdoenet.com.json")));
        erc721.mintDomain1of1(lite,      0xd4b1663418193d9c5f022b58783e5766185519680b546cd604c9c2018a05db5, "robdoe.com",      "151.0990,-33.7047", btreeRoot, cid, string(abi.encodePacked("ipfs://", cid, "/robdoe.com.json")));
        erc721.mintDomain1of1(lite,      0xb56de3a0237e4632b1740fdbe118162aa33b4f5ad000000000000000009c74aa, "robertdoe.pw",    "151.0990,-33.7047", btreeRoot, cid, string(abi.encodePacked("ipfs://", cid, "/robertdoe.pw.json")));
        erc721.mintDomain1of1(lite,      0x47daf2552063d304f8ebac2153c91d79c62e381c000000000000000000fd433b, "aiagency101.pw",  "151.0990,-33.7047", btreeRoot, cid, string(abi.encodePacked("ipfs://", cid, "/aiagency101.pw.json")));

        uint256[] memory ids = new uint256[](4); ids[0] = 1; ids[1] = 2; ids[2] = 3; ids[3] = 4;
        uint256[] memory amts = new uint256[](4); amts[0] = 10; amts[1] = 64; amts[2] = 12; amts[3] = 1;
        erc1155.mintBatchModules(primary, ids, amts, btreeRoot); erc1155.mintBatchModules(lite, ids, amts, atmHash);
        vm.stopBroadcast();
    }
}
