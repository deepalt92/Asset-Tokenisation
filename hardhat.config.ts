import { HardhatUserConfig } from "hardhat/config";
import "@nomicfoundation/hardhat-toolbox";
import "@openzeppelin/hardhat-upgrades";
const config: HardhatUserConfig = {
  solidity: {
    compilers: [
      {
        version: '0.8.20',
        settings: {
        // enable optimizer and viaIR to mitigate "stack too deep" issues
          optimizer: {
            enabled: true,
            runs: 200
          },
        viaIR: true
        }
      },
      {
        version: '0.8.28',
        settings: {
        // enable optimizer and viaIR to mitigate "stack too deep" issues
          optimizer: {
            enabled: true,
            runs: 200
          },
        viaIR: true
        }
      }
    ]
  },
};

export default config;
