const drizzleConfig = {
  schema: "./src/server/db/schema.ts",
  out: "./drizzle",
  dialect: "postgresql",
  dbCredentials: {
    url: process.env.DATABASE_URL || "postgres://localhost:5432/callcut_social_agent",
  },
};

export default drizzleConfig;
