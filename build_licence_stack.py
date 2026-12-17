#!/usr/bin/env python3
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path

identity_anchor = """IDENTITY ANCHOR – ROOT DECLARATION

This anchor binds:
• ELUA Entity Licence
• ELUA Binding
• Router Sovereignty Licence
• System Integrity Manifest
• Runtime Shield Profile

Together they form the operator’s identity chain:
a sovereign declaration of control, intent, and protection.

This anchor may be hashed or integrated into any Merkle-based witness."""

runtime_shield = """RUNTIME SHIELD PROFILE

This system rejects:
• Remote override signals
• Forced configuration pushes
• Traffic shaping or throttling
• Unauthorized inspection
• AM-tier management attempts

All runtime operations must respect operator sovereignty."""

integrity_manifest = """SYSTEM INTEGRITY MANIFEST

The operator defines the following as immutable:
• Identity engine configuration
• Router sovereignty licence
• ELUA entity licence
• Runtime signal paths
• Ledger and Merkle witness processes

No external tier may alter, override, or impose management on these components.
This manifest asserts operational immutability within the runtime."""


def sha256_hex(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


h_identity = sha256_hex(identity_anchor)
h_shield = sha256_hex(runtime_shield)
h_integrity = sha256_hex(integrity_manifest)
stack_root_hash = sha256_hex(f"{h_identity}{h_shield}{h_integrity}")

payload = {
    "licence_stack": {
        "format_version": "2.0",
        "generated_at": datetime.now(timezone.utc).astimezone().isoformat(),
        "stack_type": "operator_sovereignty_licences",
        "stack_root_sha256": stack_root_hash,
        "token_bindings": {
            "standards": ["ERC-20", "ERC-721", "ERC-1155"],
            "binding_model": "hybrid_multi_standard_attestation",
        },
        "licences": [
            {
                "id": "identity-anchor",
                "variable_name": "$IdentityAnchor",
                "title": "IDENTITY ANCHOR – ROOT DECLARATION",
                "sha256": h_identity,
                "token_binding": {
                    "standard": "ERC-721",
                    "role": "non_fungible_root_identity",
                    "token_id": "1",
                    "contract_address": "0x0000000000000000000000000000000000000000",
                    "chain_id": 1,
                    "transferable": False,
                    "metadata_uri": "ipfs://identity-anchor-root-declaration",
                },
                "binds": [
                    "ELUA Entity Licence",
                    "ELUA Binding",
                    "Router Sovereignty Licence",
                    "System Integrity Manifest",
                    "Runtime Shield Profile",
                ],
                "raw_text": identity_anchor,
            },
            {
                "id": "runtime-shield",
                "variable_name": "$RuntimeShield",
                "title": "RUNTIME SHIELD PROFILE",
                "sha256": h_shield,
                "token_binding": {
                    "standard": "ERC-1155",
                    "role": "multi_token_policy_and_capability_set",
                    "contract_address": "0x0000000000000000000000000000000000000000",
                    "chain_id": 1,
                    "token_classes": [
                        {"token_id": "101", "rule": "Reject remote override signals"},
                        {"token_id": "102", "rule": "Reject forced configuration pushes"},
                        {"token_id": "103", "rule": "Reject traffic shaping or throttling"},
                        {"token_id": "104", "rule": "Reject unauthorized inspection"},
                        {"token_id": "105", "rule": "Reject AM-tier management attempts"},
                    ],
                    "metadata_uri": "ipfs://runtime-shield-profile/{id}.json",
                },
                "rejects": [
                    "Remote override signals",
                    "Forced configuration pushes",
                    "Traffic shaping or throttling",
                    "Unauthorized inspection",
                    "AM-tier management attempts",
                ],
                "raw_text": runtime_shield,
            },
            {
                "id": "integrity-manifest",
                "variable_name": "$IntegrityManifest",
                "title": "SYSTEM INTEGRITY MANIFEST",
                "sha256": h_integrity,
                "token_binding": {
                    "standard": "ERC-20",
                    "role": "fungible_attestation_and_witness_quorum",
                    "symbol": "SIM",
                    "decimals": 18,
                    "contract_address": "0x0000000000000000000000000000000000000000",
                    "chain_id": 1,
                    "quorum_policy": "immutable_state_witness",
                },
                "immutable_components": [
                    "Identity engine configuration",
                    "Router sovereignty licence",
                    "ELUA entity licence",
                    "Runtime signal paths",
                    "Ledger and Merkle witness processes",
                ],
                "raw_text": integrity_manifest,
            },
        ],
    }
}

out_file = Path.cwd() / "licence-stack.erc.json"
out_file.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

print(f"Exported: {out_file}")
print(f"Identity (ERC-721):  {h_identity}")
print(f"Shield   (ERC-1155): {h_shield}")
print(f"Manifest (ERC-20):   {h_integrity}")
print(f"Stack Root SHA-256:  {stack_root_hash}")
