# 🏠 Tenant Security Deposit Escrow Smart Contract

A secure and transparent blockchain-based escrow system for managing tenant security deposits using Stacks blockchain and Clarity smart contracts.

## ✨ Features

- 🔒 **Secure Escrow**: Deposits are held in a smart contract, ensuring neither party can manipulate funds
- 🤝 **Fair Dispute Resolution**: Built-in dispute mechanism with third-party arbitration
- 💰 **Damage Claims**: Landlords can claim damages with tenant approval required
- ⏰ **Automatic Release**: Deposits automatically become available to tenants after lease expiry
- 💸 **Platform Fees**: Configurable fee structure for platform sustainability
- 🛡️ **Owner Controls**: Emergency functions and parameter adjustments for contract owner

## 🚀 Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- [Stacks Wallet](https://www.hiro.so/wallet) for interacting with the contract
- Basic understanding of Clarity smart contracts

### Installation

1. Clone the repository:
```bash
git clone <repository-url>
cd Tenant-Security-Deposit-Escrow
```

2. Check contract validity:
```bash
clarinet check
```

3. Run tests:
```bash
npm install
npm test
```

## 📖 Usage

### For Landlords 🏢

#### 1. Create a Lease
```clarity
(contract-call? .Tenant-Security-Deposit-Escrow create-lease 
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ; tenant address
    u5000000  ; deposit amount (5 STX)
    u1000000  ; monthly rent (1 STX)  
    u52560    ; lease duration (1 year in blocks)
    "123 Main St, Apt 4B")  ; property address
```

#### 2. Report Damage (after lease ends)
```clarity
(contract-call? .Tenant-Security-Deposit-Escrow report-damage
    u1        ; lease ID
    u2000000  ; claimed amount (2 STX)
    "Damaged carpet in living room requiring replacement")
```

#### 3. End Lease Early
```clarity
(contract-call? .Tenant-Security-Deposit-Escrow end-lease u1)
```

### For Tenants 🏠

#### 1. Pay Security Deposit
```clarity
(contract-call? .Tenant-Security-Deposit-Escrow pay-deposit u1)
```

#### 2. Approve/Reject Damage Claims
```clarity
(contract-call? .Tenant-Security-Deposit-Escrow approve-damage-claim 
    u1     ; lease ID
    true)  ; approval (true/false)
```

#### 3. Release Deposit (after lease expiry)
```clarity
(contract-call? .Tenant-Security-Deposit-Escrow release-deposit u1)
```

### For Both Parties ⚖️

#### Initiate Dispute
```clarity
(contract-call? .Tenant-Security-Deposit-Escrow initiate-dispute
    u1  ; lease ID
    "Disagreement about cleaning fees and normal wear")
```

## 🔍 Read-Only Functions

### Check Lease Details
```clarity
(contract-call? .Tenant-Security-Deposit-Escrow get-lease u1)
```

### Check Deposit Status
```clarity
(contract-call? .Tenant-Security-Deposit-Escrow get-deposit u1)
```

### View Contract Balance
```clarity
(contract-call? .Tenant-Security-Deposit-Escrow get-contract-balance)
```

## ⚙️ Contract Parameters

| Parameter | Default Value | Description |
|-----------|---------------|-------------|
| Platform Fee Rate | 2.5% (250/10000) | Fee charged on deposit releases |
| Dispute Window | 1440 blocks (~1 day) | Time after lease ends to claim deposits |
| Minimum Deposit | 1 STX | Minimum required deposit amount |

## 🛠️ Owner Functions

Only the contract owner can execute these functions:

- `set-platform-fee-rate`: Adjust platform fees (max 10%)
- `set-dispute-window`: Change dispute resolution timeframe  
- `set-min-deposit`: Update minimum deposit requirement
- `resolve-dispute`: Arbitrate disputes between parties
- `emergency-withdraw`: Emergency fund recovery

## 🔄 Process Flow

1. **Lease Creation** 📝
   - Landlord creates lease with tenant details
   - Contract generates unique lease ID

2. **Deposit Payment** 💳
   - Tenant pays security deposit to contract
   - Funds are locked in escrow

3. **Lease Period** 🏡
   - Both parties can terminate lease early
   - Deposit remains secure in contract

4. **Lease End** 🔚
   - Landlord can report damages
   - Tenant approves/rejects damage claims
   - Automatic release after dispute window

5. **Dispute Resolution** ⚖️
   - Either party can initiate dispute
   - Contract owner arbitrates resolution
   - Funds released to winning party

## 🚨 Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u100 | ERR-OWNER-ONLY | Function restricted to contract owner |
| u101 | ERR-UNAUTHORIZED | Caller not authorized for this action |
| u102 | ERR-LEASE-NOT-FOUND | Lease ID does not exist |
| u103 | ERR-LEASE-EXISTS | Lease ID already exists |
| u104 | ERR-INVALID-AMOUNT | Invalid amount provided |
| u105 | ERR-ALREADY-PAID | Deposit already paid |
| u106 | ERR-NOT-PAID | Deposit not yet paid |
| u107 | ERR-DISPUTE-EXISTS | Active dispute prevents action |
| u108 | ERR-LEASE-ACTIVE | Lease is still active |
| u109 | ERR-LEASE-EXPIRED | Lease has expired |
| u110 | ERR-INSUFFICIENT-FUNDS | Insufficient contract funds |
| u111 | ERR-ALREADY-RELEASED | Deposit already released |
| u112 | ERR-TOO-EARLY | Action attempted too early |

## 🔐 Security Features

- ✅ Access control for all functions
- ✅ Input validation and bounds checking
- ✅ Safe arithmetic operations
- ✅ Emergency recovery mechanisms
- ✅ Dispute resolution system
- ✅ Transparent fee structure

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.


## 📞 Support

For questions or support, please open an issue in the repository or contact the development team.

---

**⚠️ Disclaimer**: This smart contract is provided as-is. Users should conduct their own security audits before using in production environments.
