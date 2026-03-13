# BoardRoomX

**Version:** 1.0.0

BoardRoomX provides transparent on-chain mechanics for C-suite appointments and strategic-direction mandates. Board members propose, vote on, and ratify executive appointments and strategic initiatives with full auditability on the Stacks blockchain.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
- [Constants and Configuration](#constants-and-configuration)
- [Contract Functions](#contract-functions)
  - [Board Management](#board-management)
  - [Proposal Creation](#proposal-creation)
  - [Voting](#voting)
  - [Proposal Finalization and Execution](#proposal-finalization-and-execution)
  - [Read-Only Functions](#read-only-functions)
- [Error Codes](#error-codes)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Usage Examples](#usage-examples)
- [License](#license)

---

## Overview

BoardRoomX is a Clarity smart contract deployed on the Stacks blockchain. It implements a decentralized corporate governance system where board members can:

1. Manage board membership.
2. Propose appointments or removals of C-suite executives (CEO, CFO, CTO, COO, CMO).
3. Propose strategic mandates that guide organizational direction.
4. Vote on proposals with quorum-based resolution.
5. Execute passed proposals to effect on-chain state changes.

All actions are recorded immutably on-chain, providing a transparent and auditable governance trail.

---

## Features

- **Board Membership Registry** -- Maintain an on-chain list of active board members with block-height timestamps.
- **Three Proposal Types** -- Support for executive appointments, executive removals, and strategic mandates.
- **Time-Bounded Voting** -- Each proposal has a configurable voting window (default: 144 blocks, approximately 24 hours).
- **Quorum Enforcement** -- Proposals require a configurable quorum percentage (default: 50%) of board members to participate, with a simple majority to pass.
- **One Vote Per Member** -- Each board member may cast exactly one vote (for or against) per proposal.
- **Proposal Lifecycle** -- Clear state transitions: Active, Passed, Rejected, and Executed.
- **C-Suite Role Tracking** -- On-chain mapping of five recognized C-suite roles to their current occupants.
- **Mandate Ledger** -- Permanent record of enacted strategic mandates.
- **Owner-Gated Administration** -- The contract deployer serves as the initial board chairperson with exclusive authority to remove board members.

---

## Architecture

```
Board Members
     |
     v
 Proposals (Appointment / Removal / Mandate)
     |
     v
  Voting (For / Against)
     |
     v
 Finalization (Quorum Check)
     |
     v
  Execution (State Change)
     |
     +---> csuite-roles map (appointment/removal)
     +---> mandates map (strategic mandate)
```

---

## Constants and Configuration

### Proposal Types

| Constant | Value | Description |
|---|---|---|
| `PROPOSAL_TYPE_APPOINTMENT` | `u1` | Appoint a nominee to a C-suite role |
| `PROPOSAL_TYPE_REMOVAL` | `u2` | Remove an executive from a C-suite role |
| `PROPOSAL_TYPE_MANDATE` | `u3` | Enact a strategic mandate |

### Proposal Statuses

| Constant | Value | Description |
|---|---|---|
| `STATUS_ACTIVE` | `u1` | Proposal is open for voting |
| `STATUS_PASSED` | `u2` | Proposal met quorum and majority |
| `STATUS_REJECTED` | `u3` | Proposal failed quorum or majority |
| `STATUS_EXECUTED` | `u4` | Proposal effects have been applied |

### C-Suite Roles

| Constant | Value | Role |
|---|---|---|
| `ROLE_CEO` | `u1` | Chief Executive Officer |
| `ROLE_CFO` | `u2` | Chief Financial Officer |
| `ROLE_CTO` | `u3` | Chief Technology Officer |
| `ROLE_COO` | `u4` | Chief Operating Officer |
| `ROLE_CMO` | `u5` | Chief Marketing Officer |

### Voting Duration

The default voting window is **144 blocks** (approximately 24 hours at ~10 minutes per block).

### Quorum

The default quorum is **50%** of active board members. A proposal passes when the number of total votes meets or exceeds the quorum threshold and votes-for exceed votes-against.

---

## Contract Functions

### Board Management

#### `initialize`

```
(define-public (initialize))
```

| Parameter | Type | Description |
|---|---|---|
| -- | -- | -- |

Initializes the contract by adding the deployer (`CONTRACT_OWNER`) as the first board member. Must be called once before any other operations. Can only be called by the contract deployer.

**Returns:** `(ok true)` on success.

---

#### `add-board-member`

```
(define-public (add-board-member (new-member principal)))
```

| Parameter | Type | Description |
|---|---|---|
| `new-member` | `principal` | The Stacks address of the new board member |

Adds a new member to the board. The caller must be an active board member. The target principal must not already be an active board member.

**Returns:** `(ok true)` on success.

---

#### `remove-board-member`

```
(define-public (remove-board-member (member principal)))
```

| Parameter | Type | Description |
|---|---|---|
| `member` | `principal` | The Stacks address of the board member to remove |

Removes an active board member. Restricted to the contract owner (chairperson). The owner cannot remove themselves.

**Returns:** `(ok true)` on success.

---

### Proposal Creation

#### `propose-appointment`

```
(define-public (propose-appointment
    (title (string-ascii 80))
    (description (string-ascii 256))
    (role-id uint)
    (nominee principal)))
```

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 80` | Short title for the proposal |
| `description` | `string-ascii 256` | Detailed description of the appointment rationale |
| `role-id` | `uint` | The C-suite role identifier (`u1` through `u5`) |
| `nominee` | `principal` | The Stacks address of the proposed appointee |

Creates a proposal to appoint a nominee to a vacant C-suite role. The role must not currently be occupied. Only active board members may create proposals.

**Returns:** `(ok uint)` -- the new proposal ID.

---

#### `propose-removal`

```
(define-public (propose-removal
    (title (string-ascii 80))
    (description (string-ascii 256))
    (role-id uint)))
```

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 80` | Short title for the proposal |
| `description` | `string-ascii 256` | Detailed description of the removal rationale |
| `role-id` | `uint` | The C-suite role identifier of the executive to remove |

Creates a proposal to remove the current occupant of a C-suite role. The role must currently be occupied. The nominee field is auto-populated with the current occupant.

**Returns:** `(ok uint)` -- the new proposal ID.

---

#### `propose-mandate`

```
(define-public (propose-mandate
    (title (string-ascii 80))
    (description (string-ascii 256))))
```

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 80` | Short title for the mandate |
| `description` | `string-ascii 256` | Detailed description of the strategic mandate |

Creates a proposal for a strategic mandate. Mandates are not tied to a specific role or nominee. They represent organizational directives that the board wishes to formally ratify.

**Returns:** `(ok uint)` -- the new proposal ID.

---

### Voting

#### `vote`

```
(define-public (vote (proposal-id uint) (vote-for bool)))
```

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to vote on |
| `vote-for` | `bool` | `true` to vote in favor, `false` to vote against |

Casts a vote on an active proposal. The proposal must not be expired. Each board member may only vote once per proposal.

**Returns:** `(ok true)` on success.

---

### Proposal Finalization and Execution

#### `finalize-proposal`

```
(define-public (finalize-proposal (proposal-id uint)))
```

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to finalize |

Finalizes a proposal after its voting window has expired. Checks whether quorum was met and whether the majority voted in favor. Updates the proposal status to either `STATUS_PASSED` or `STATUS_REJECTED`. Can be called by anyone.

**Returns:** `(ok uint)` -- the resulting status (`u2` for passed, `u3` for rejected).

---

#### `execute-proposal`

```
(define-public (execute-proposal (proposal-id uint)))
```

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the passed proposal to execute |

Executes a passed proposal, applying its effects on-chain:

- **Appointment:** Sets the nominee as the occupant of the specified C-suite role.
- **Removal:** Deletes the occupant from the specified C-suite role.
- **Mandate:** Records the mandate in the permanent mandates ledger.

Only active board members may execute proposals. The proposal must have a status of `STATUS_PASSED` and must not have been previously executed.

**Returns:** `(ok true)` on success.

---

### Read-Only Functions

#### `get-proposal`

```
(define-read-only (get-proposal (proposal-id uint)))
```

Returns the full proposal record for the given proposal ID, or `none` if not found.

---

#### `get-proposal-count`

```
(define-read-only (get-proposal-count))
```

Returns the current total number of proposals created.

---

#### `get-board-member`

```
(define-read-only (get-board-member (who principal)))
```

Returns the board membership record for the given principal, including `added-at` block height and `active` status. Returns `none` if the principal was never added.

---

#### `get-board-member-count`

```
(define-read-only (get-board-member-count))
```

Returns the current number of active board members.

---

#### `get-csuite-role`

```
(define-read-only (get-csuite-role (role-id uint)))
```

Returns the current occupant record for a given C-suite role, including `occupant` principal, `appointed-at` block height, and `appointed-via` proposal ID. Returns `none` if the role is vacant.

---

#### `get-vote`

```
(define-read-only (get-vote (proposal-id uint) (voter principal)))
```

Returns the vote record for a specific voter on a specific proposal. Returns `none` if the voter has not voted.

---

#### `has-voted`

```
(define-read-only (has-voted (proposal-id uint) (voter principal)))
```

Returns `true` if the given principal has voted on the specified proposal, `false` otherwise.

---

#### `get-mandate`

```
(define-read-only (get-mandate (mandate-id uint)))
```

Returns the enacted mandate record for the given mandate ID (which corresponds to the original proposal ID). Returns `none` if not found.

---

#### `get-quorum-percentage`

```
(define-read-only (get-quorum-percentage))
```

Returns the current quorum percentage required for proposals to pass.

---

#### `get-role-name`

```
(define-read-only (get-role-name (role-id uint)))
```

Returns a human-readable string for the given role ID (e.g., `"CEO"`, `"CFO"`). Returns `ERR_INVALID_ROLE` if the role ID is not recognized.

---

## Error Codes

| Code | Constant | Description |
|---|---|---|
| `u100` | `ERR_NOT_AUTHORIZED` | Caller is not authorized to perform this action |
| `u101` | `ERR_ALREADY_BOARD_MEMBER` | Principal is already an active board member |
| `u102` | `ERR_NOT_BOARD_MEMBER` | Caller or target is not an active board member |
| `u103` | `ERR_PROPOSAL_NOT_FOUND` | No proposal exists with the given ID |
| `u104` | `ERR_PROPOSAL_EXPIRED` | Proposal voting period has ended |
| `u105` | `ERR_PROPOSAL_STILL_ACTIVE` | Proposal voting period has not yet ended |
| `u106` | `ERR_ALREADY_VOTED` | Caller has already voted on this proposal |
| `u107` | `ERR_INVALID_ROLE` | Role ID is not within the recognized range (1-5) |
| `u108` | `ERR_ROLE_OCCUPIED` | C-suite role already has an occupant |
| `u109` | `ERR_ROLE_NOT_OCCUPIED` | C-suite role has no current occupant |
| `u110` | `ERR_PROPOSAL_ALREADY_EXECUTED` | Proposal has already been executed or is not active |
| `u111` | `ERR_PROPOSAL_NOT_PASSED` | Proposal has not achieved passed status |
| `u112` | `ERR_INVALID_INPUT` | Input validation failed |
| `u113` | `ERR_CANNOT_REMOVE_SELF` | Contract owner cannot remove themselves from the board |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or later)
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for mainnet/testnet deployment)
- Node.js v18+ (for integration tests, optional)

### Setup

1. **Install Clarinet:**

```bash
brew install clarinet
```

Or download from the [Clarinet releases page](https://github.com/hirosystems/clarinet/releases).

2. **Create a new Clarinet project:**

```bash
clarinet new boardroomx
cd boardroomx
```

3. **Add the contract:**

Save the BoardRoomX contract source to `contracts/boardroomx.clar`.

4. **Register the contract in the project:**

Open `Clarinet.toml` and verify that the contract is listed:

```toml
[contracts.boardroomx]
path = "contracts/boardroomx.clar"
clarity_version = 2
epoch = 2.5
```

5. **Validate the contract:**

```bash
clarinet check
```

---

## Testing

### Running Tests with Clarinet

1. **Create a test file** at `tests/boardroomx.test.ts`:

```typescript
import { describe, it, expect } from "vitest";
import { Cl } from "@stacks/transactions";

describe("BoardRoomX", () => {
  it("should initialize the contract with the deployer as a board member", () => {
    const accounts = simnet.getAccounts();
    const deployer = accounts.get("deployer")!;

    const result = simnet.callPublicFn(
      "boardroomx",
      "initialize",
      [],
      deployer
    );
    expect(result.result).toBeOk(Cl.bool(true));

    const member = simnet.callReadOnlyFn(
      "boardroomx",
      "get-board-member",
      [Cl.principal(deployer)],
      deployer
    );
    expect(member.result).toBeSome();
  });

  it("should allow a board member to add another member", () => {
    const accounts = simnet.getAccounts();
    const deployer = accounts.get("deployer")!;
    const wallet1 = accounts.get("wallet_1")!;

    simnet.callPublicFn("boardroomx", "initialize", [], deployer);

    const result = simnet.callPublicFn(
      "boardroomx",
      "add-board-member",
      [Cl.principal(wallet1)],
      deployer
    );
    expect(result.result).toBeOk(Cl.bool(true));
  });

  it("should allow creating and voting on an appointment proposal", () => {
    const accounts = simnet.getAccounts();
    const deployer = accounts.get("deployer")!;
    const wallet1 = accounts.get("wallet_1")!;
    const nominee = accounts.get("wallet_2")!;

    simnet.callPublicFn("boardroomx", "initialize", [], deployer);
    simnet.callPublicFn(
      "boardroomx",
      "add-board-member",
      [Cl.principal(wallet1)],
      deployer
    );

    const proposal = simnet.callPublicFn(
      "boardroomx",
      "propose-appointment",
      [
        Cl.stringAscii("Appoint CEO"),
        Cl.stringAscii("Nominating a new CEO for the organization"),
        Cl.uint(1),
        Cl.principal(nominee),
      ],
      deployer
    );
    expect(proposal.result).toBeOk(Cl.uint(1));

    const vote = simnet.callPublicFn(
      "boardroomx",
      "vote",
      [Cl.uint(1), Cl.bool(true)],
      deployer
    );
    expect(vote.result).toBeOk(Cl.bool(true));
  });
});
```

2. **Run the test suite:**

```bash
clarinet test
```

### Interactive Console

Launch the Clarinet console for manual interaction:

```bash
clarinet console
```

Example session:

```clarity
>> (contract-call? .boardroomx initialize)
(ok true)

>> (contract-call? .boardroomx add-board-member 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
(ok true)

>> (contract-call? .boardroomx propose-appointment "Appoint CEO" "Initial CEO selection" u1 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
(ok u1)

>> (contract-call? .boardroomx vote u1 true)
(ok true)
```

---

## Deployment

### Testnet Deployment

1. **Configure your deployment plan** in `deployments/default.testnet-plan.yaml`, or generate one:

```bash
clarinet deployments generate --testnet
```

2. **Ensure your deployer wallet is funded** with testnet STX. Use the [Stacks testnet faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

3. **Deploy to testnet:**

```bash
clarinet deployments apply --testnet
```

4. **Verify the deployment** on the [Stacks Explorer](https://explorer.hiro.so/?chain=testnet) by searching for your contract address.

### Mainnet Deployment

1. **Generate the mainnet deployment plan:**

```bash
clarinet deployments generate --mainnet
```

2. **Review the deployment plan** in `deployments/default.mainnet-plan.yaml`. Confirm contract names, paths, and the deployer address.

3. **Ensure your deployer wallet has sufficient STX** to cover transaction fees.

4. **Deploy to mainnet:**

```bash
clarinet deployments apply --mainnet
```

### Post-Deployment

After deployment, call `initialize` to register the deployer as the first board member:

```bash
stx call_contract_func <deployer-address> boardroomx initialize --testnet
```

Then add additional board members using `add-board-member` before creating any proposals.

---

## Usage Examples

### Full Governance Workflow

1. **Initialize the contract** (deployer only, one-time):

```clarity
(contract-call? .boardroomx initialize)
```

2. **Add board members:**

```clarity
(contract-call? .boardroomx add-board-member 'SP2...)
(contract-call? .boardroomx add-board-member 'SP3...)
```

3. **Create an appointment proposal:**

```clarity
(contract-call? .boardroomx propose-appointment
  "Appoint Jane Doe as CTO"
  "Jane brings 15 years of blockchain engineering leadership"
  u3
  'SP4...)
;; Returns (ok u1)
```

4. **Board members vote:**

```clarity
;; Member 1 votes in favor
(contract-call? .boardroomx vote u1 true)

;; Member 2 votes in favor
(contract-call? .boardroomx vote u1 true)
```

5. **Finalize after the voting window (144 blocks):**

```clarity
(contract-call? .boardroomx finalize-proposal u1)
;; Returns (ok u2) if passed
```

6. **Execute the passed proposal:**

```clarity
(contract-call? .boardroomx execute-proposal u1)
;; CTO role is now assigned on-chain
```

7. **Verify the appointment:**

```clarity
(contract-call? .boardroomx get-csuite-role u3)
;; Returns (some { occupant: 'SP4..., appointed-at: <block>, appointed-via: u1 })
```

---

## License

This project is provided as-is for educational and governance purposes. Verify all contract logic through independent audit before production deployment.