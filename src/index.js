import { createApp } from "./server.js";
import { DEFAULT_BIAS } from "./assign.js";
import { MAX_BIAS } from "./party.js";

const port = Number(process.env.PORT ?? 8787);
const bias = process.env.MAIN_BIAS === undefined ? DEFAULT_BIAS : Number(process.env.MAIN_BIAS);
const keys = (process.env.API_KEY ?? "dev-key")
  .split(",")
  .map((key) => key.trim())
  .filter(Boolean);

if (!Number.isInteger(port) || port < 1 || port > 65535) {
  console.error("PORT must be a number from 1 to 65535");
  process.exit(1);
}
if (!Number.isFinite(bias) || bias < 0 || bias > MAX_BIAS) {
  console.error(`MAIN_BIAS must be a number from 0 to ${MAX_BIAS}`);
  process.exit(1);
}
if (keys.length === 0) {
  console.error("API_KEY is empty");
  process.exit(1);
}

const { server } = createApp({ keys, bias });
server.listen(port, () => {
  console.log(`Farming party API listening on http://localhost:${port}`);
  if (!process.env.API_KEY) console.log('No API_KEY set. Clients can use "dev-key".');
  console.log(`Main account bias: ${bias}`);
});