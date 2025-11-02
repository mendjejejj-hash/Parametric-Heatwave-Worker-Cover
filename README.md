# Parametric Heatwave Worker Cover

Worker safety cover triggered by wet-bulb globe temperature (WBGT).

## Overview

The Parametric Heatwave Worker Cover is a decentralized insurance system designed to protect outdoor workers from extreme heat conditions. Using real-time environmental data, this system automatically triggers payouts when dangerous heat thresholds are exceeded, ensuring workers receive compensation for hazardous working conditions.

## System Architecture

This project consists of three interconnected smart contracts that work together to provide comprehensive heat-related coverage:

### 1. WBGT Oracle Contract (`wbgt-oracle.clar`)

The oracle contract serves as the primary data source for environmental conditions:

- **Functionality**: Calculates Wet-Bulb Globe Temperature (WBGT) from multiple environmental inputs
- **Inputs**: Temperature, humidity, wind speed, and solar radiation
- **Purpose**: Provides accurate heat stress measurements that account for all environmental factors affecting worker safety
- **Data Management**: Stores historical readings and maintains data integrity

### 2. Policy and Roster Contract (`policy-and-roster.clar`)

The policy management contract handles worker registration and coverage administration:

- **Worker Registration**: Enrolls individual workers and crew groups
- **Site Management**: Tracks multiple work sites and their associated crews
- **Shift Scheduling**: Manages different work shifts and their coverage periods
- **Policy Administration**: Defines coverage terms, limits, and eligibility criteria
- **Roster Tracking**: Maintains active worker lists by location and time

### 3. Event Payouts Contract (`event-payouts.clar`)

The payout contract automates claim processing and fund distribution:

- **Tiered Payout System**: Adjusts compensation based on exposure duration and heat severity
- **Automatic Triggers**: Executes payouts when WBGT thresholds are exceeded
- **Severity Levels**: Categorizes heat events (moderate, high, extreme) with corresponding payout multipliers
- **Duration Tracking**: Calculates total exposure time for each heat event
- **Fund Management**: Handles premium collection and payout distribution

## How It Works

1. **Registration**: Workers or their employers register with the policy contract, providing site and shift information
2. **Monitoring**: The WBGT oracle continuously receives environmental data and calculates heat stress levels
3. **Threshold Detection**: When WBGT exceeds predefined safety thresholds, a heat event is recorded
4. **Automatic Payout**: The event payout contract calculates compensation based on:
   - Heat severity level
   - Duration of exposure
   - Number of affected workers
   - Policy coverage terms
5. **Distribution**: Funds are automatically distributed to affected workers' accounts

## WBGT Calculation

The Wet-Bulb Globe Temperature is a composite metric that considers:

- **Air Temperature**: Ambient heat in the environment
- **Humidity**: Moisture content affecting perspiration efficiency
- **Wind Speed**: Air movement that aids cooling
- **Solar Radiation**: Direct and indirect sun exposure

This comprehensive measurement provides a more accurate representation of heat stress than simple temperature readings.

## Coverage Tiers

The system implements multiple severity levels:

- **Level 1 (Caution)**: WBGT 27.8-29.4°C - Monitoring triggered, no payout
- **Level 2 (Moderate)**: WBGT 29.5-31.0°C - Basic payout rate
- **Level 3 (High)**: WBGT 31.1-32.2°C - Enhanced payout (1.5x multiplier)
- **Level 4 (Extreme)**: WBGT >32.2°C - Maximum payout (2.5x multiplier)

Duration multipliers increase payouts for prolonged exposure.

## Key Features

- **Parametric Design**: Payouts trigger automatically based on objective environmental data
- **No Claims Process**: Eliminates paperwork and claim disputes
- **Real-time Response**: Immediate payout execution when conditions are met
- **Transparent**: All policies, thresholds, and calculations are visible on-chain
- **Scalable**: Supports individual workers, crews, and multiple work sites
- **Preventive Focus**: Encourages employers to implement heat safety measures

## Use Cases

- Construction workers in extreme climates
- Agricultural field workers during harvest season
- Outdoor manufacturing and warehouse operations
- Road construction and maintenance crews
- Landscaping and groundskeeping teams
- Any outdoor workforce exposed to heat stress

## Technical Stack

- **Blockchain**: Stacks blockchain using Clarity smart contracts
- **Language**: Clarity (version 2)
- **Development Tool**: Clarinet
- **Testing Framework**: Clarinet testing suite

## Getting Started

### Prerequisites

- Clarinet CLI installed
- Node.js and npm
- Git

### Installation

```bash
git clone https://github.com/mendjejejj-hash/Parametric-Heatwave-Worker-Cover.git
cd Parametric-Heatwave-Worker-Cover
npm install
```

### Testing

```bash
clarinet check
clarinet test
```

### Deployment

```bash
clarinet console
# Follow deployment instructions for your target network
```

## Contract Interaction

### Registering a Worker

```clarity
(contract-call? .policy-and-roster register-worker 
  u1 ;; site-id
  u1 ;; shift-id
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM) ;; worker address
```

### Submitting WBGT Data

```clarity
(contract-call? .wbgt-oracle submit-reading 
  u32 ;; temperature (Celsius)
  u75 ;; humidity (percentage)
  u5  ;; wind speed (m/s)
  u850) ;; solar radiation (W/m²)
```

### Processing Payouts

```clarity
(contract-call? .event-payouts process-heat-event 
  u1 ;; site-id
  u3 ;; severity-level
  u240) ;; duration (minutes)
```

## Safety Standards

This system references OSHA heat safety guidelines and international standards for occupational heat stress:

- ACGIH TLV for Heat Stress
- ISO 7243 (Hot environments)
- NIOSH heat stress recommendations

## Future Enhancements

- Integration with IoT weather stations
- Mobile app for worker notifications
- Multi-region support with different thresholds
- Historical analytics dashboard
- Premium calculation based on risk assessment
- Integration with wearable device data

## Contributing

Contributions are welcome! Please submit pull requests or open issues for bugs and feature requests.

## License

MIT License

## Disclaimer

This system is designed to supplement, not replace, employer safety obligations. Workers should always follow heat safety protocols regardless of coverage status.

## Contact

For questions or support, please open an issue on GitHub.

---

**Built with Clarity on Stacks** 🔥
