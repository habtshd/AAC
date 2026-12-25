// Runs start-up schema statements in as few network calls as possible.
//
// Cloudflare allows one request only 50 subrequests (free plan). Sending the
// statements one at a time went over that on a cold start, so the first request
// after the server had been idle failed with a 500.
export async function runSchema(env, sql, statements) {
  if (sql.batch) {
    try {
      await sql.batch(env.DATABASE_URL, statements);
      return;
    } catch (err) {
      console.error('schema batch failed, running one by one', String(err));
    }
  }
  // One by one: for a database with no batch call, or if the batch failed.
  for (const text of statements) await sql(env.DATABASE_URL, text, []);
}
