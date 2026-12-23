import Dashboard from "../dashboard";
import Login from "./signin";
export const metadata = { title: "Sign in | Talentra" };
export default function Page() {
  return process.env.TALENTRA_API_ORIGIN ? (
    <Dashboard authenticatedOnly />
  ) : (
    <Login demo />
  );
}
