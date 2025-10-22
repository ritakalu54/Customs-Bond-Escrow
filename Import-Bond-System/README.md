# Customs Bond Escrow Contract

## Overview

The Customs Bond Escrow Contract is a decentralized escrow system designed for international trade customs bonds. It enables importers to post bonds that are automatically released upon customs compliance verification or forfeited upon failure to meet compliance requirements.

## Key Features

- Automated escrow management for customs bonds
- Compliance-based release mechanisms
- Authorized customs official verification system
- Automatic forfeiture for expired bonds
- Transparent verification record tracking
- Administrative controls for fund management

## Contract Architecture

### Bond Lifecycle States

1. **Active (Status 1)**: Bond is established and awaiting compliance verification
2. **Released (Status 2)**: Bond successfully verified and funds returned to importer
3. **Forfeited (Status 3)**: Bond failed compliance or expired, funds retained by contract

### Compliance Verification States

- **Pending (0)**: Awaiting verification
- **Verified (1)**: Compliance requirements met
- **Failed (2)**: Compliance requirements not met

## Financial Parameters

- **Minimum Bond Amount**: 1,000,000 microSTX (1 STX)
- **Maximum Bond Amount**: 1,000,000,000,000 microSTX (1,000,000 STX)
- **Maximum Compliance Period**: 52,560 blocks (approximately 1 year)

## Core Functions

### Administrative Functions

#### grant-official-authorization
Grants verification authority to a customs official.

**Parameters:**
- `official-address` (principal): Address of the customs official to authorize

**Access**: Contract administrator only

**Returns**: `(ok true)` on success

#### revoke-official-authorization
Revokes verification authority from a customs official.

**Parameters:**
- `official-address` (principal): Address of the customs official to revoke

**Access**: Contract administrator only

**Returns**: `(ok true)` on success

#### transfer-forfeited-funds
Allows administrator to withdraw accumulated forfeited funds.

**Parameters:**
- `withdrawal-amount` (uint): Amount in microSTX to withdraw

**Access**: Contract administrator only

**Returns**: `(ok true)` on success

### Bond Management Functions

#### establish-bond-escrow
Creates a new customs bond escrow with specified parameters.

**Parameters:**
- `bond-amount` (uint): Amount in microSTX to escrow
- `compliance-deadline-block` (uint): Block height deadline for compliance
- `declaration-hash` (buff 32): Hash of customs declaration document
- `release-conditions` (string-utf8 500): Description of release requirements

**Access**: Any user (importer)

**Returns**: `(ok bond-identifier)` with the new bond ID

**Requirements:**
- Bond amount must be within valid range
- Compliance deadline must be in the future and within maximum period
- Valid declaration hash and release conditions

#### record-compliance-verification
Processes compliance verification and triggers bond resolution.

**Parameters:**
- `bond-identifier` (uint): ID of the bond to verify
- `verification-result` (uint): Result of verification (1 for verified, 2 for failed)
- `inspector-notes` (string-utf8 500): Notes from the customs inspector
- `evidence-hash` (buff 32): Hash of supporting documentation

**Access**: Authorized customs officials only

**Returns**: `(ok true)` on success

**Automatic Actions:**
- If verified: Releases bond funds to importer
- If failed: Forfeits bond funds to contract

#### handle-expired-bond
Processes automatic forfeiture of bonds that exceed their compliance deadline.

**Parameters:**
- `bond-identifier` (uint): ID of the expired bond

**Access**: Contract administrator or authorized customs officials

**Returns**: `(ok true)` on success

**Requirements:**
- Bond must be active
- Current block height must exceed compliance deadline

### Read-Only Functions

#### query-bond-details
Retrieves complete bond record information.

**Parameters:**
- `bond-identifier` (uint): ID of the bond to query

**Returns**: `(ok (optional bond-data))`

#### query-verification-details
Retrieves compliance verification record details.

**Parameters:**
- `bond-identifier` (uint): ID of the bond to query

**Returns**: `(ok (optional verification-data))`

#### query-active-bond-count
Returns the current count of active bonds in the system.

**Returns**: Current active bond count (uint)

#### query-next-bond-identifier
Returns the next bond identifier that will be assigned.

**Returns**: Next bond identifier (uint)

#### query-forfeited-funds-balance
Returns the total balance of forfeited funds held by the contract.

**Returns**: Balance in microSTX (uint)

#### check-bond-expiration
Determines whether a bond has exceeded its compliance deadline.

**Parameters:**
- `bond-identifier` (uint): ID of the bond to check

**Returns**: `(ok true)` if expired and active, `(ok false)` otherwise

#### check-official-authorization
Checks the authorization status of a customs official.

**Parameters:**
- `official-address` (principal): Address to check

**Returns**: Boolean indicating authorization status

## Error Codes

- `ERR-UNAUTHORIZED-ACCESS (u100)`: Caller lacks required permissions
- `ERR-BOND-NOT-FOUND (u101)`: Bond identifier does not exist
- `ERR-BOND-ALREADY-EXISTS (u102)`: Bond identifier already in use
- `ERR-INSUFFICIENT-BOND-AMOUNT (u103)`: Insufficient funds for operation
- `ERR-BOND-NOT-ACTIVE (u104)`: Bond is not in active status
- `ERR-BOND-ALREADY-RELEASED (u105)`: Bond has already been released
- `ERR-BOND-ALREADY-FORFEITED (u106)`: Bond has already been forfeited
- `ERR-INVALID-COMPLIANCE-STATUS (u107)`: Invalid compliance verification result
- `ERR-COMPLIANCE-PERIOD-EXPIRED (u108)`: Compliance deadline has passed
- `ERR-INVALID-BOND-AMOUNT (u109)`: Bond amount outside valid range
- `ERR-TRANSFER-FAILED (u110)`: STX transfer operation failed
- `ERR-INVALID-INPUT (u111)`: Invalid input parameter provided
- `ERR-ZERO-AMOUNT (u112)`: Amount cannot be zero

## Data Structures

### bond-records
Stores all bond escrow records with the following fields:
- `importer-address`: Principal who created the bond
- `escrowed-amount`: Amount held in escrow
- `current-status`: Current lifecycle state
- `creation-block`: Block when bond was created
- `compliance-deadline-block`: Deadline for compliance verification
- `verification-state`: Current compliance state
- `declaration-document-hash`: Hash of customs declaration
- `release-requirement-description`: Description of compliance requirements

### customs-official-registry
Registry of authorized customs officials:
- `is-authorized`: Authorization status
- `authorization-block`: Block when authorization was granted

### verification-records
Detailed records of verification events:
- `verifying-official`: Official who performed verification
- `verification-block`: Block when verification occurred
- `verification-notes`: Inspector's notes
- `supporting-documents-hash`: Hash of supporting evidence

## Usage Workflow

### For Importers

1. Call `establish-bond-escrow` with bond amount, deadline, declaration hash, and release conditions
2. Wait for customs official to verify compliance
3. If verified, funds are automatically returned
4. If failed or expired, funds are forfeited

### For Customs Officials

1. Administrator must first authorize official via `grant-official-authorization`
2. Review bond details using `query-bond-details`
3. Verify compliance and call `record-compliance-verification` with result
4. System automatically releases or forfeits bond based on verification result

### For Contract Administrator

1. Authorize and revoke customs officials as needed
2. Monitor expired bonds and call `handle-expired-bond` when necessary
3. Withdraw forfeited funds using `transfer-forfeited-funds`

## Security Considerations

- Only the contract administrator can authorize customs officials
- Only authorized customs officials can verify compliance
- Bonds can only be verified before the compliance deadline
- Once a bond is released or forfeited, its state cannot be changed
- All transfers are validated and protected against common vulnerabilities