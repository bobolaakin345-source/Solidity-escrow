# Solidity Escrow

A three-party ETH escrow contract (buyer, seller, arbiter) built and tested with Foundry.

## How it works

1. The buyer funds the escrow with ETH.
2. The buyer can release the funds to the seller.
3. If there's a disagreement, the buyer or seller raises a dispute.
4. The arbiter resolves the dispute, paying either the seller or refunding the buyer.

## Tests

```bash
forge test
```

The suite has 28 tests covering funding, release, disputes, resolution, constructor validation, and ETH transfer failures.

Reentrancy: `testCEIBlocksReentrantRelease` uses a standalone escrow whose only protection is the checks-effects-interactions ordering. Moving the ETH transfer above the state updates makes it fail.

## Setup

```bash
git clone --recurse-submodules https://github.com/bobolaakin345-source/Solidity-escrow.git
cd Solidity-escrow
forge test
```
# Solidity Escrow

A three-party ETH escrow contract (buyer, seller, arbiter) built and tested with Foundry.

## How it works

1. The buyer funds the escrow with ETH.
2. The buyer can release the funds to the seller.
3. If there's a disagreement, the buyer or seller raises a dispute.
4. The arbiter resolves the dispute, paying either the seller or refunding the buyer.

## Tests

```bash
forge test
```

The suite has 28 tests covering funding, release, disputes, resolution, constructor validation, and ETH transfer failures.

Reentrancy: `testCEIBlocksReentrantRelease` uses a standalone escrow whose only protection is the checks-effects-interactions ordering. Moving the ETH transfer above the state updates makes it fail.

## Setup

```bash
git clone --recurse-submodules https://github.com/bobolaakin345-source/Solidity-escrow.git
cd Solidity-escrow
forge test
```
