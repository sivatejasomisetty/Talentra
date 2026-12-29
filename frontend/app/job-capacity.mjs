// One job cannot absorb another job's excess joins.
export function jobCapacity(jobs) {
  let positions = 0,
    covered = 0,
    applications = 0,
    excess = 0;
  const rows = jobs.map((job) => {
    if (
      !Number.isSafeInteger(job.positions) ||
      job.positions < 1 ||
      !Number.isSafeInteger(job.applications) ||
      job.applications < 0 ||
      !Number.isSafeInteger(job.joined) ||
      job.joined < 0 ||
      job.joined > job.applications
    )
      throw Error("Invalid posting capacity");
    const counted = Math.min(job.joined, job.positions);
    positions += job.positions;
    covered += counted;
    applications += job.applications;
    excess += job.joined - counted;
    return {
      ...job,
      gap: job.positions - counted,
      excess: job.joined - counted,
    };
  });
  return {
    rows,
    positions,
    covered,
    applications,
    excess,
    gap: positions - covered,
  };
}
