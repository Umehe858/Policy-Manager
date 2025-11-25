# Simple Insurance Policy Manager

A decentralized insurance platform smart contract built on Stacks blockchain, enabling automated policy management, premium collection, and claims processing with transparent on-chain settlement.

## Overview

This contract provides a complete insurance management system where administrators create policies, policyholders pay premiums into reserve pools, and claims adjudicators review and process claims. All transactions are recorded on-chain, ensuring transparency and automated payouts for approved claims.

## Key Features

- **Automated Policy Management**: Create and manage insurance policies with customizable terms
- **Reserve Pool System**: Premiums are pooled and held in escrow for claim payouts
- **Claims Adjudication**: Designated adjudicators review and approve/deny claims
- **Instant Payouts**: Approved claims are paid automatically from reserve pools
- **Complete Audit Trail**: All actions are logged on-chain for transparency and compliance
- **Role-Based Access**: Separate roles for administrators, adjudicators, and policyholders
- **Policy Term Enforcement**: Time-bound policies with automatic expiration

## Core Concepts

### Insurance Policy
A coverage agreement with defined premium amounts, coverage limits, policy terms, and a designated claims adjuster who manages enrollments and claim decisions.

### Reserve Pool
Accumulated premiums from enrolled policyholders, held in the contract as escrow to fund approved claim payouts.

### Claims Adjuster
Trusted party responsible for enrolling policyholders after premium payment and adjudicating claims. Can be transferred to a new adjuster if needed.

### Policy Term
Duration in blocks during which the policy is active. Claims must be filed and adjudicated within this period.

## Contract Functions

### System Initialization

#### `make-operational`
```clarity
(make-operational)
```
Activates the insurance system.
- **Access**: Administrator (contract deployer) only
- **Returns**: `(ok true)` on success

### Policy Management

#### `create-policy`
```clarity
(create-policy (coverage-name (string-ascii 50))
               (premium-amount uint)
               (coverage-limit uint)
               (claims-adjuster principal)
               (policy-term uint))
```
Creates a new insurance policy.
- **Parameters**:
  - `coverage-name`: Policy name/description (max 50 characters)
  - `premium-amount`: STX amount required per policyholder
  - `coverage-limit`: Maximum payout per claim
  - `claims-adjuster`: Principal authorized to enroll holders and adjudicate claims
  - `policy-term`: Policy duration in blocks
- **Returns**: Policy ID
- **Validation**: Coverage limit must exceed premium amount
- **Note**: Policy creator cannot be the claims adjuster

#### `pay-premium`
```clarity
(pay-premium (policy-id uint))
```
Pay premium to join a policy.
- **Parameters**: `policy-id` - ID of policy to join
- **Action**: Transfers premium amount from sender to contract escrow
- **Note**: Payment alone doesn't grant coverage; adjuster must enroll the holder

#### `enroll-policyholder`
```clarity
(enroll-policyholder (policy-id uint) (holder principal))
```
Adjuster enrolls a policyholder after premium payment verification.
- **Parameters**:
  - `policy-id`: Target policy
  - `holder`: Principal to enroll
- **Access**: Claims adjuster only
- **Action**: Adds holder to policy and increments reserve pool by premium amount
- **Note**: Adjuster cannot enroll themselves

### Claims Processing

#### `file-claim`
```clarity
(file-claim (policy-id uint) (payout-requested uint))
```
Policyholder files an insurance claim.
- **Parameters**:
  - `policy-id`: Policy to claim against
  - `payout-requested`: STX amount requested (must not exceed coverage limit)
- **Access**: Enrolled policyholders only
- **Deadline**: Must be within policy term from effective date
- **Returns**: Claim ID
- **Status**: Claim marked as "under-review"

#### `adjudicate-claim`
```clarity
(adjudicate-claim (claim-id uint) (approve bool))
```
Claims adjuster reviews and decides on a claim.
- **Parameters**:
  - `claim-id`: ID of claim to adjudicate
  - `approve`: `true` to approve and pay, `false` to deny
- **Access**: Claims adjuster only
- **Deadline**: Must adjudicate within policy term from claim filing
- **Action**: If approved, transfers payout from reserve pool to claimant
- **Status**: Updates claim to "paid" or "denied"

### Administrative Functions

#### `transfer-adjuster-role`
```clarity
(transfer-adjuster-role (policy-id uint) (new-adjuster principal))
```
Transfers claims adjuster responsibilities to a new principal.
- **Parameters**:
  - `policy-id`: Policy to update
  - `new-adjuster`: New adjuster principal
- **Access**: Current claims adjuster only
- **Note**: Cannot transfer to self

### Read-Only Functions

#### `retrieve-policy`
Retrieves policy details by ID.

#### `retrieve-claim`
Retrieves claim details by ID.

#### `retrieve-audit`
Retrieves audit entry by ID.

#### `total-audits`
Returns total number of audit entries.

## Workflow Example

### Standard Insurance Flow

1. **System Activation**: Administrator calls `make-operational`

2. **Policy Creation**: Administrator creates a policy
   ```clarity
   (create-policy "Auto Insurance" u500000 u5000000 'SP2...ADJUSTER u52560)
   ;; Premium: 0.5 STX, Coverage: 5 STX, Term: ~1 year (52560 blocks)
   ```

3. **Premium Payment**: User pays premium to join
   ```clarity
   (pay-premium u1)
   ```

4. **Enrollment**: Adjuster verifies payment and enrolls user
   ```clarity
   (enroll-policyholder u1 'SP3...USER)
   ```

5. **Claim Filing**: Enrolled user files a claim
   ```clarity
   (file-claim u1 u2000000)  ;; Requesting 2 STX payout
   ```

6. **Claim Adjudication**: Adjuster reviews and decides
   ```clarity
   (adjudicate-claim u1 true)  ;; Approve: automatic payout to claimant
   (adjudicate-claim u2 false) ;; Deny: no payout
   ```

## Reserve Pool Mechanics

The reserve pool operates on a simple aggregation model:
- Each enrollment adds one premium to the pool
- Approved claims deduct payout amounts from the pool
- Pool must have sufficient balance for payouts
- No automatic refunds or dividend distributions

**Example**:
- Policy premium: 1 STX, Coverage limit: 10 STX
- 5 users enrolled: Reserve pool = 5 STX
- User A claims 3 STX (approved): Reserve pool = 2 STX
- User B claims 3 STX (would fail - insufficient reserves)

## Security Model

### Role Separation
- **Administrator**: System activation and policy creation
- **Claims Adjuster**: Enrollment and claim decisions
- **Policyholders**: Premium payment and claim filing

### Access Controls
- Adjudicators cannot enroll themselves or create policies where they're the adjuster
- Only enrolled policyholders can file claims
- Only designated adjusters can enroll holders and adjudicate claims

### Time-Based Protection
- Claims must be filed within policy term
- Adjudication must occur within policy term from filing date
- Expired policies cannot accept new claims

### Financial Safeguards
- Premiums held in contract escrow
- Payouts only possible with sufficient reserve pool balance
- Coverage limits enforced at claim filing
- All transfers logged in audit trail

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u800 | `err-admin-access` | Not the administrator |
| u801 | `err-not-operational` | System not activated |
| u802 | `err-operational` | System already operational |
| u803 | `err-policy-invalid` | Policy does not exist |
| u804 | `err-premium-insufficient` | Insufficient premium/funds |
| u805 | `err-not-policyholder` | Not enrolled in policy |
| u806 | `err-claim-invalid` | Invalid claim reference |
| u807 | `err-coverage-name-empty` | Empty coverage name |
| u808 | `err-premium-zero` | Premium cannot be zero |
| u809 | `err-coverage-limit-invalid` | Invalid coverage limit |
| u810 | `err-identifier-invalid` | Invalid identifier |
| u811 | `err-payout-failed` | Payout failed |
| u812 | `err-adjuster-unauthorized` | Not the claims adjuster |
| u813 | `err-adjuster-self` | Cannot self-adjudicate |
| u814 | `err-term-expired` | Policy term expired |

## Data Structures

### Insurance Policies Map
Stores policy metadata including coverage name, reserve pool balance, premium requirements, coverage limits, enrolled policyholders list, claims adjuster, policy term, and effective date.

### Insurance Claims Map
Records each claim with policy reference, claimant identity, payout amount requested, claim status, and filing date.

### Audit Entries Map
Comprehensive log of all system actions with associated policy IDs, claim IDs, involved parties, and monetary values for compliance and transparency.

## Use Cases

### Parametric Insurance
Automated payouts based on verifiable conditions (weather data, flight delays, etc.) with blockchain-based claims.

### Peer-to-Peer Insurance
Community members pool premiums and collectively manage claims through designated adjudicators.

### Microinsurance
Small-premium policies for specific short-term coverage needs with instant settlement.

### Escrow-Based Coverage
Premium pooling with transparent reserve management for specific risk categories.

## Limitations

- Maximum 200 policyholders per policy
- Claims adjuster is trusted for enrollment and claim decisions
- No automated claim verification (requires adjuster review)
- No partial payouts or appeals process
- Reserve pool shared across all policyholders (no individual accounts)
- No premium refunds for unused coverage

## Considerations for Production Use

### Smart Contract Risk
- Audit contract code thoroughly before mainnet deployment
- Test all workflows on testnet extensively
- Consider adding emergency pause functionality
- Implement multi-signature requirements for high-value policies

### Adjuster Selection
- Choose reputable, trustworthy claims adjudicators
- Consider implementing adjuster bonding/staking
- Monitor adjudication patterns for suspicious activity
- Use adjuster rotation for long-term policies

### Reserve Management
- Set premium amounts that adequately fund expected claims
- Monitor reserve pool levels regularly
- Consider implementing reserve ratio requirements
- Plan for pool depletion scenarios

### Legal Compliance
- Ensure compliance with insurance regulations in applicable jurisdictions
- Maintain proper licensing if required
- Implement KYC/AML procedures as needed
- Consult legal counsel before deployment

## Development & Testing

Test these critical scenarios on testnet:
- Multiple enrollments and reserve pool accumulation
- Claim filing and adjudication workflows
- Insufficient reserve pool handling
- Policy term expiration enforcement
- Adjuster role transfer
- Edge cases for all error conditions

## Integration Notes

### Off-Chain Components Recommended
- Premium payment verification system
- Claims documentation submission portal
- Adjudication decision support tools
- Reserve pool monitoring dashboard
- Automated alerts for policy expiration

### Oracle Integration
Consider integrating price feeds or parametric data oracles for:
- Automated claim triggering based on verifiable events
- Real-time reserve pool valuation
- Premium pricing adjustments

## Future Enhancements

Potential upgrades for future versions:
- Multi-signature adjudication requirements
- Appeals process for denied claims
- Premium refunds for early cancellation
- Dynamic premium pricing based on risk
- Reinsurance pool integration
- Automated underwriting criteria

