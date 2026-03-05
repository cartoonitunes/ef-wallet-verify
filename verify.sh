#!/bin/bash
# Verify Ethereum Foundation Multisig Wallet source code
# Contract: 0xde0b295669a9fd93d5f28d9ec85e40f4cb697bae
# Compiler: solc v0.1.1+commit.6ff4cd6, optimizer ON
# Source: ethereum/dapp-bin commit 29bbe13f (Jul 23, 2015)

set -e

ADDR="0xde0b295669a9fd93d5f28d9ec85e40f4cb697bae"
SOLJSON="soljson-v0.1.1+commit.6ff4cd6.js"
SOLJSON_URL="https://binaries.soliditylang.org/bin/${SOLJSON}"

echo "=== Ethereum Foundation Multisig Wallet - Source Verification ==="
echo ""

# Download solc if needed
if [ ! -f "$SOLJSON" ]; then
    echo "Downloading ${SOLJSON}..."
    curl -sL "$SOLJSON_URL" -o "$SOLJSON"
fi

# Compile with optimization
echo "Compiling wallet.sol (optimizer ON)..."
node -e "
const Module = require('./${SOLJSON}');
const fs = require('fs');
const compile = Module.cwrap('compileJSON', 'string', ['string', 'number']);
const source = fs.readFileSync('wallet.sol', 'utf8');
const result = JSON.parse(compile(source, 1));
if (result.errors) { console.error('Errors:', result.errors); process.exit(1); }
const bc = result.contracts['Wallet'].bytecode;
fs.writeFileSync('compiled-init.txt', bc);
console.log('Compiled init bytecode: ' + bc.length + ' chars');
"

# Fetch on-chain runtime bytecode
echo "Fetching on-chain runtime bytecode..."
if command -v cast &>/dev/null; then
    cast code "$ADDR" --rpc-url https://eth.drpc.org 2>/dev/null | sed 's/^0x//' | tr -d '\n' > onchain-runtime.txt
elif command -v curl &>/dev/null; then
    curl -s -X POST https://eth.drpc.org -H "Content-Type: application/json" \
        -d "{\"jsonrpc\":\"2.0\",\"method\":\"eth_getCode\",\"params\":[\"$ADDR\",\"latest\"],\"id\":1}" \
        | node -e "process.stdin.on('data',d=>{const r=JSON.parse(d).result;process.stdout.write(r.replace('0x',''))})" \
        > onchain-runtime.txt
else
    echo "Need cast or curl to fetch on-chain bytecode"
    exit 1
fi
echo "On-chain runtime bytecode: $(wc -c < onchain-runtime.txt | tr -d ' ') chars"

# Compare
echo ""
echo "Comparing..."
node -e "
const compiled = require('fs').readFileSync('compiled-init.txt','utf8');
const onchain = require('fs').readFileSync('onchain-runtime.txt','utf8').trim();
const idx = compiled.indexOf(onchain);
if (idx >= 0) {
    const extracted = compiled.slice(idx, idx + onchain.length);
    if (extracted === onchain) {
        console.log('✅ EXACT MATCH');
        console.log('   Runtime bytecode found at offset ' + idx + ' in init code');
        console.log('   Matched ' + onchain.length + '/' + onchain.length + ' chars (100%)');
    } else {
        console.log('❌ Partial match at offset ' + idx);
    }
} else {
    console.log('❌ NO MATCH - runtime bytecode not found in compiled output');
}
"

# Cleanup temp files
rm -f compiled-init.txt onchain-runtime.txt
