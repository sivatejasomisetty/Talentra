export function utc(value) {
  const match =
    typeof value === "string" &&
    value.match(
      /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.(\d{1,6}))?(?:Z|[+-]\d\d:\d\d)$/,
    );
  if (!match) throw Error("An explicit timestamp offset is required");
  const iso = new Date(value).toISOString();
  return iso.slice(0, 19) + (match[1] ? "." + match[1] : "") + "Z";
}
