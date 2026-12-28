import Home from "./home";
export default function Page() {
  return <Home connected={Boolean(process.env.TALENTRA_API_ORIGIN)} />;
}
