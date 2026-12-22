import { envConfig } from './env.config.js';

export const dbConfig = {
  control: {
    connectionString: envConfig.POSTGRES_CONTROL_URL,
    max: 15,
    idleTimeoutMillis: 30_000,
    connectionTimeoutMillis: 5_000,
  },
  dataRw: {
    connectionString: envConfig.POSTGRES_DATA_RW_URL,
    max: 15,
    idleTimeoutMillis: 30_000,
    connectionTimeoutMillis: 5_000,
  },
  dataRo: {
    connectionString: envConfig.POSTGRES_DATA_RO_URL,
    max: 15,
    idleTimeoutMillis: 30_000,
    connectionTimeoutMillis: 5_000,
  },
  provisioner: {
    connectionString: envConfig.POSTGRES_PROVISIONER_URL,
    max: 5,
    idleTimeoutMillis: 30_000,
    connectionTimeoutMillis: 5_000,
  },
  dedicatedPoolMaxEntries: 50,
  dedicatedPoolMaxConnections: 3,
};
