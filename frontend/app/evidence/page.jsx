import { readFile } from "node:fs/promises";
import path from "node:path";
import snapshot from "../benchmark/results.json";
import archive from "../studio/archive.json";
import { project } from "./data.mjs";
import { comparison, historical } from "./trial.mjs";
import Review from "./review";
export const dynamic = "force-dynamic";
async function local(name) {
  try {
    return JSON.parse(
      await readFile(
        path.resolve(process.cwd(), "../benchmark-results", name),
        "utf8",
      ),
    );
  } catch (error) {
    if (error.code === "ENOENT") return null;
    throw error;
  }
}
export default async function Evidence() {
  let raw = null,
    warning = false;
  const enabled =
    process.env.TALENTRA_LOCAL_EVIDENCE === "1" && !process.env.VERCEL;
  let report,
    trial = null;
  if (enabled) {
    try {
      trial = comparison(await local("recruiter.json"));
    } catch {
      trial = { status: "invalid" };
    }
  }
  try {
    if (enabled) raw = await local("field.json");
    report = project(raw, snapshot, archive);
  } catch {
    warning = true;
    report = project(null, snapshot, archive);
  }
  return (
    <Review
      report={report}
      warning={warning}
      enabled={enabled}
      trial={trial}
      history={historical(snapshot)}
    />
  );
}
