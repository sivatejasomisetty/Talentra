import Dashboard from "./dashboard";
import Benchmark from "./benchmark/page";
export default function Page() {
  return process.env.TALENTRA_API_ORIGIN ? (
    <Dashboard authenticatedOnly />
  ) : (
    <Benchmark />
  );
}
