import Dashboard from "../dashboard";
import InsightsSimulation from "./simulation";
import { selectInsightsMode } from "./mode.mjs";

export const metadata = { title: "Analytics | Talentra" };

export default function Page() {
  return selectInsightsMode(process.env.TALENTRA_API_ORIGIN) === "live" ? (
    <Dashboard />
  ) : (
    <InsightsSimulation />
  );
}
