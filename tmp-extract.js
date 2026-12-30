import fs from "node:fs";

const path =
  "C:/Users/matsn/.cursor/projects/c-Users-matsn-farming-api/agent-transcripts/f695edbb-db26-4f0c-a096-d6058d5ae6a7/f695edbb-db26-4f0c-a096-d6058d5ae6a7.jsonl";
const lines = fs.readFileSync(path, "utf8").split(/\n/);
const line = lines.find((entry) => entry.includes("webhookURL"));
const parsed = JSON.parse(line);
const text = parsed.message.content.map((part) => part.text || "").join("\n");
const start = text.indexOf("local Players");
const body = text
  .slice(start)
  .replace(/https:\/\/discordapp\.com\/api\/webhooks\/\d+\/\S+/g, "WEBHOOK_REDACTED");
console.log(body.slice(0, 25000));
