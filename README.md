# UrbanForest-Canopy-Tracker

## Overview

UrbanForest-Canopy-Tracker is a blockchain-based urban tree monitoring system that tracks and incentivizes ecosystem services provided by urban forests. The platform combines IoT sensors, satellite imagery, and blockchain technology to measure, verify, and compensate for the environmental benefits of urban trees including air quality improvement, cooling effects, and biodiversity enhancement.

## System Description

Urban forests play a critical role in improving city livability by filtering air pollutants, reducing heat island effects, sequestering carbon dioxide, and providing habitat for wildlife. However, property owners who maintain these valuable assets often lack direct incentives for their environmental stewardship.

This system creates a transparent, verifiable framework for:
- **Tracking individual trees** with species, age, health status, and precise GPS coordinates
- **Monitoring environmental data** through air quality sensors, temperature readings, and canopy coverage imaging
- **Calculating ecosystem benefits** including CO2 removal, particulate matter filtration, and cooling degree-hours
- **Compensating stakeholders** based on verified environmental services provided
- **Incentivizing community participation** in tree planting and maintenance activities

## Smart Contracts

### 1. tree-registry
Maintains a comprehensive catalog of urban trees with detailed metadata including species identification, planting date, current health assessment, and geographic coordinates. Supports registration, updates, and queries for individual trees.

### 2. ecosystem-oracle
Integrates real-world environmental data from air quality sensors (PM2.5, PM10, NOx, O3), temperature monitoring stations, and satellite-based canopy coverage imaging. Provides verified data feeds for benefit calculations.

### 3. benefit-metrics
Calculates quantifiable environmental benefits based on tree characteristics and sensor data:
- **Carbon sequestration**: Annual CO2 removal in kilograms
- **Air purification**: PM2.5 and other pollutants filtered
- **Urban cooling**: Cooling degree-hours provided through shade and evapotranspiration
- **Biodiversity value**: Habitat quality scores

### 4. impact-payments
Distributes compensation to property owners based on verified ecosystem services. Payment amounts are calculated from benefit metrics and configured rate schedules. Supports transparent tracking of all payments with full audit trail.

### 5. planting-incentives
Tokenizes volunteer contributions to urban forestry including tree planting events, maintenance activities (watering, pruning, mulching), and community education programs. Creates a gamified system to encourage sustained participation.

## Key Features

- **Decentralized verification**: Blockchain ensures transparent, tamper-proof records
- **Data-driven compensation**: Payments tied to actual measured environmental benefits
- **Community engagement**: Token rewards for volunteer forestry work
- **Scalable monitoring**: Integration with IoT sensor networks and satellite imagery
- **Long-term tracking**: Multi-decade records of tree growth and ecosystem impact

## Technology Stack

- **Blockchain**: Stacks blockchain with Clarity smart contracts
- **Data Sources**: IoT air quality sensors, weather stations, satellite imagery
- **Development**: Clarinet for local development and testing

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/zainfaruq813-blip/UrbanForest-Canopy-Tracker.git

# Navigate to project directory
cd UrbanForest-Canopy-Tracker

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

## Contract Architecture

The system uses a modular architecture with five independent smart contracts:

```
tree-registry → Records tree inventory data
       ↓
ecosystem-oracle → Provides environmental sensor data
       ↓
benefit-metrics → Calculates ecosystem services
       ↓
impact-payments → Distributes compensation
       ↓
planting-incentives → Rewards volunteer activities
```

Each contract operates independently without cross-contract calls, ensuring simplicity and reliability.

## Use Cases

### For Property Owners
- Register trees on your property
- Receive compensation for ecosystem services
- Track long-term environmental impact
- Demonstrate environmental stewardship

### For Municipalities
- Monitor urban forest health and coverage
- Quantify environmental benefits of green infrastructure
- Target tree planting in high-impact areas
- Engage residents in urban forestry

### For Volunteers
- Earn tokens for tree planting and maintenance
- Track personal environmental contributions
- Participate in community forestry programs
- Build reputation in environmental stewardship

## Environmental Impact

Urban forests provide measurable benefits:
- **Air quality**: A mature tree can filter 60+ pounds of pollutants annually
- **Carbon**: Trees sequester 48 pounds of CO2 per year on average
- **Cooling**: Strategic tree placement can reduce local temperatures by 2-9°F
- **Stormwater**: Tree canopies intercept rainfall, reducing runoff
- **Biodiversity**: Urban trees provide habitat for birds, insects, and small mammals

## Contributing

We welcome contributions! Please see our contributing guidelines for details on submitting pull requests, reporting issues, and proposing new features.

## License

This project is licensed under the MIT License.

## Contact

For questions or collaboration opportunities, please open an issue on GitHub.

---

**Built with Clarity on Stacks blockchain**
