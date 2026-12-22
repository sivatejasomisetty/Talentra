// Illustrative assumptions only. Each daily cohort splits into four review speeds.
export function scenario(at) {
  const cells = [], cohorts = [];
  let seed = 7293, total = 0;
  const random = () => (seed = seed * 16807 % 2147483647) / 2147483647;
  const end = Date.parse(at.slice(0,10));
  for (let age = 364; age >= 0; age--) {
    const time = new Date(end - age * 86400000);
    const date = time.toISOString().slice(0,10);
    const m = time.getUTCMonth();
    const demand = [0.47,1.31,1.23,1.12,1.05,0.89,0.56][time.getUTCDay()]
      * [1.23,1.08,0.94,0.89,1.02,1.11,1.17,1.05,1.18,0.97,0.88,0.66][m]
      * (1 - age / 1700);
    for (const [source, base, pass] of [
      ["direct", 480, 0.25], ["recruiter", 208, 0.43],
      ["referral", 134, 0.56], ["consultant", 86, 0.37],
      ["campus", [1,2,7,8].includes(m) ? 310 : 53, 0.32],
    ]) {
      const counts = {}, reached = [0,0,0,0,0,0];
      const add = (key,n) => { counts[key] = (counts[key] || 0) + n; };
      for (const speed of [0.55,0.9,1.25,2.3]) {
        let n = Math.round(base * demand * (0.68 + random()*0.64) / 4);
        total += n;
        const stages = ["applied","screening","shortlisted","interview","offered","joined"];
        const rates = [0.87,pass,0.53,0.27,0.74];
        for (let i=0; i<6; i++) {
          reached[i] += n;
          if (i===5 || age < [3,8,14,24,39][i] * speed) {
            add(stages[i],n);
            break;
          }
          const next = Math.floor(n * rates[i] * (0.9 + random()*0.2) + random());
          const withdrawn = Math.round((n-next) * [0.29,0.06,0.23,0.13,1][i]);
          add("withdrawn",withdrawn);
          add("rejected",n-next-withdrawn);
          n = next;
        }
      }
      cohorts.push([date,source,reached]);
      for (const [status,n] of Object.entries(counts))
        if (n) cells.push([date,source,status,n]);
    }
  }
  return { simulated:true, at, total, cells, cohorts };
}
