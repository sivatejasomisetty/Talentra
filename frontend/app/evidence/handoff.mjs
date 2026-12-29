const integer = (n) => Number.isSafeInteger(n) && n >= 0;

export function matchesHandoff(data, snapshot, archive, version) {
  const fields = [
    "captured",
    "bytes",
    "checkedCells",
    "tables",
    "rls",
    "forced",
    "version",
    "checkout",
    "profiles",
    "jobs",
    "applications",
    "grants",
  ];
  return (
    !!data &&
    !!archive &&
    Object.keys(data).length === fields.length &&
    fields.every((key) => Object.hasOwn(data, key)) &&
    data.captured === snapshot.at &&
    data.captured === archive.at &&
    data.checkedCells === snapshot.cells.length &&
    data.checkedCells === archive.checkedCells &&
    data.version === archive.version &&
    data.checkout === version &&
    data.tables === archive.tables &&
    data.applications === snapshot.total &&
    data.jobs === snapshot.jobs &&
    data.profiles === snapshot.audit.profiles &&
    data.applications <= 5000000 &&
    data.applications >= 1000000 &&
    data.grants <= 1000 &&
    [data.bytes, data.rls, data.forced, data.grants, data.tables].every(
      integer,
    ) &&
    data.bytes > 0 &&
    data.forced <= data.rls &&
    data.rls <= data.tables
  );
}

export function batchPlan(done, size, batch) {
  const target = 5000000,
    remaining = target - done;
  if (
    !integer(done) ||
    done < 1000000 ||
    done >= target ||
    ![25000, 50000, 100000].includes(size)
  )
    throw Error("Invalid handoff workload");
  const count = Math.ceil(remaining / size);
  if (!integer(batch) || batch < 1 || batch > count)
    throw Error("Invalid batch");
  const first = done + (batch - 1) * size + 1;
  const last = Math.min(target, first + size - 1);
  return { first, last, count, remaining, after: target - last };
}
