export const edges = [0, 7, 30, 60, 90];
export const exclusions = {
  missing_date: "Publication date missing",
  scheduled: "Scheduled for later",
  expired: "Deadline passed",
  at_capacity: "At capacity",
  over_capacity: "Over capacity",
};

export function checkAge(age, metrics) {
  const count = (x) => Number.isSafeInteger(x) && x >= 0;
  const invalid = () => {
    throw Error("Open job counts do not reconcile");
  };
  if (!Array.isArray(age?.bands) || age.bands.length !== edges.length)
    invalid();
  let published = 0,
    withApplications = 0;
  for (const key of Object.keys(exclusions)) {
    if (!count(age[key])) invalid();
    published += age[key];
  }
  age.bands.forEach((band, i) => {
    if (
      band?.start_day !== edges[i] ||
      !count(band.jobs) ||
      !count(band.without_applications) ||
      band.without_applications > band.jobs
    )
      invalid();
    published += band.jobs;
    withApplications += band.jobs - band.without_applications;
  });
  const minimumJoins = age.at_capacity + 2 * age.over_capacity;
  if (
    published !== metrics.published_jobs ||
    minimumJoins > metrics.joined ||
    withApplications + minimumJoins > metrics.applications
  )
    invalid();
}

export function ageSummary(bands, threshold) {
  let total = 0,
    older = 0,
    quiet = 0;
  for (const row of bands) {
    total += row.jobs;
    if (row.start_day >= threshold) {
      older += row.jobs;
      quiet += row.without_applications;
    }
  }
  return { total, older, quiet };
}
