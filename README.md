
## Overview

The Rental Deposit Protection contract acts as a trustless intermediary that holds tenant security deposits in escrow throughout the duration of a rental lease. When the lease ends, the landlord can either return the full deposit to the tenant or claim a portion (or all) for damages, with dispute resolution mechanisms built in.

## Core Features

- **Deposit Creation**: Landlords can create deposit agreements with specific terms
- **Secure Escrow**: Deposits are held safely in the contract until lease completion
- **Flexible Release**: Multiple release mechanisms including full return, partial claims, and disputed resolutions
- **Time-Based Controls**: Lease end dates and claim deadlines enforce automated rules
- **Dispute Management**: Built-in arbitration system for disagreements
- **Multi-Party Support**: Landlords can manage multiple properties and tenants simultaneously
- **Transparent Tracking**: All deposit states and transactions are recorded on-chain

## Contract Functions

### Public Functions

#### `create-deposit-agreement`
Landlord initiates a new deposit agreement specifying tenant, amount, lease dates, and property details.

#### `fund-deposit`
Tenant funds the deposit agreement by sending the required STX amount to escrow.

#### `release-full-deposit`
Landlord releases the entire deposit back to the tenant after lease ends.

#### `claim-deposit`
Landlord claims a specific amount from the deposit for damages or unpaid rent.

#### `dispute-claim`
Tenant disputes a landlord's claim, triggering arbitration process.

#### `resolve-dispute`
Arbitrator resolves a disputed claim by determining fair allocation.

#### `auto-release-deposit`
Anyone can trigger automatic release to tenant if landlord fails to claim within deadline.

#### `cancel-agreement`
Either party can cancel unfunded agreement before tenant deposits funds.

### Read-Only Functions

#### `get-deposit-info`
Returns complete details about a specific deposit agreement.

#### `get-deposit-status`
Returns current status of a deposit (pending, active, released, etc.).

#### `get-landlord-deposits`
Lists all deposit IDs managed by a specific landlord.

#### `get-tenant-deposit`
Returns deposit ID for a specific tenant's agreement.

## Usage Example

1. Landlord creates agreement: `(create-deposit-agreement tenant-address u1000000 property-id lease-start lease-end)`
2. Tenant funds deposit: `(fund-deposit deposit-id)`
3. At lease end, landlord either:
   - Returns full deposit: `(release-full-deposit deposit-id)`
   - Claims for damages: `(claim-deposit deposit-id u300000 "damage description")`
4. If tenant disputes: `(dispute-claim deposit-id "dispute reason")`
5. Arbitrator resolves: `(resolve-dispute deposit-id landlord-amount tenant-amount)`

## Security Considerations

- All deposit funds remain in contract custody until proper release conditions are met
- Time-locked controls prevent premature withdrawals
- Dispute mechanisms protect both parties from unfair claims
- Automatic release protects tenants from indefinite holds

## Project Structure

```
rental-deposit-protection/
├── contracts/
│   └── rental-deposit-protection.clar
├── tests/
├── settings/
├── docs/
├── Clarinet.toml
├── package.json
└── README.md
```

## Development

### Prerequisites
- Clarinet CLI installed
- Node.js and npm

### Commands
```bash
# Check contract syntax
clarinet check

# Run tests
clarinet test

# Deploy to devnet
clarinet integrate
```

## License

MIT
