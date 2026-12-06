import { appendFileSync, readFileSync } from "node:fs";

const manifest = JSON.parse(readFileSync("build/web/precache_manifest.json", "utf8"));
const paths = manifest.entries
  .filter(({ urlHashed }) => urlHashed)
  .map(({ url }) => url);
const cache = "  Cache-Control: public, max-age=31536000, immutable\n";
const assetFiles = paths.filter((path) => path.startsWith("assets/"));
const unhashedAsset = manifest.entries
  .some(({ url, urlHashed }) => url.startsWith("assets/") && !urlHashed);
const rules = (unhashedAsset ? paths : paths.filter((path) => !path.startsWith("assets/")))
  .map((path) => "/" + path + "\n" + cache);
if (!unhashedAsset && assetFiles.length) rules.push("/assets/*\n" + cache);
if (rules.length > 85) throw new Error("Too many Cloudflare _headers rules");
appendFileSync("build/web/_headers", "\n" + rules.join("\n"));
