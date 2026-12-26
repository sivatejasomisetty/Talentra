import { readFile } from "node:fs/promises";
import path from "node:path";
import snapshot from "../benchmark/results.json";
import { project } from "./data.mjs";
import Review from "./review";
export const dynamic = "force-dynamic";
export default async function Evidence() {
  let raw = null,
    warning = false;
  const enabled =
    process.env.TALENTRA_LOCAL_EVIDENCE === "1" && !process.env.VERCEL;
  let report;
  try {
    if (enabled)
      raw = JSON.parse(
        await readFile(
          path.resolve(process.cwd(), "../benchmark-results/field.json"),
          "utf8",
        ),
      );
    report = project(raw, snapshot);
  } catch {
    warning = true;
    report = project(null, snapshot);
  }
  return <Review report={report} warning={warning} enabled={enabled} />;
}
