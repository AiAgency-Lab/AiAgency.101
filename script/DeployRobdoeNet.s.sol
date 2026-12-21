// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import "forge-std/Script.sol";
import "../RobdoeNetEcoGeoSystem.sol";

contract DeployRobdoeNet is Script {
    function run() external {
        address primary   = 0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018;
        address secondary = 0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD;
        address lite      = 0x1AE2AF702063d304F8EBAC2153c91D79c62E381c;
        bytes32 btreeRoot = vm.envBytes32("BTREE_ROOT");
        string memory cid = vm.envString("IPFS_CID");

        vm.startBroadcast();
        RobdoeNetEcoGeoToken erc20   = new RobdoeNetEcoGeoToken(primary, secondary, lite);
        RobdoeNetSovereign721 erc721 = new RobdoeNetSovereign721(primary, lite);
        RobdoeNetEcoGeo1155 erc1155  = new RobdoeNetEcoGeo1155(primary, lite, string(abi.encodePacked("ipfs://", cid, "/{id}.json")));

        erc721.mintDomain1of1(lite,      uint256(uint64(0x619ded97075f5ff6)), "aiagency101.xyo", "151.0990,-33.7047", btreeRoot, cid, string(abi.encodePacked("ipfs://", cid, "/aiagency101.xyo.json")));
        erc721.mintDomain1of1(primary,   uint256(uint64(0xe1cd4e33c30c1797)), "robdoenet.com",   "151.0990,-33.7047", btreeRoot, cid, string(abi.encodePacked("ipfs://", cid, "/robdoenet.com.json")));
        erc721.mintDomain1of1(primary,   uint256(uint64(0xe65762df76dac04a)), "robdoe.com",      "151.0990,-33.7047", btreeRoot, cid, string(abi.encodePacked("ipfs://", cid, "/robdoe.com.json")));
        erc721.mintDomain1of1(secondary, uint256(uint64(0x0350d3b36c0be3be)), "robertdoe.pw",    "151.0990,-33.7047", btreeRoot, cid, string(abi.encodePacked("ipfs://", cid, "/robertdoe.pw.json")));
        erc721.mintDomain1of1(primary,   uint256(uint64(0x8470b12df9f45bed)), "aiagency101.pw",  "151.0990,-33.7047", btreeRoot, cid, string(abi.encodePacked("ipfs://", cid, "/aiagency101.pw.json")));

        uint256[] memory ids = new uint256[](3); ids[0] = 1; ids[1] = 2; ids[2] = 3;
        uint256[] memory amts = new uint256[](3); amts[0] = 10; amts[1] = 64; amts[2] = 12;
        erc1155.mintBatchModules(primary, ids, amts, btreeRoot);
        vm.stopBroadcast();
    }
}
