// One fictional Friday. Times are whole hours in the same time zone.
export const shifts = [
  {
    id: "event",
    name: "Event support",
    start: 9,
    end: 13,
    places: 1,
    others: 0,
  },
  {
    id: "stock",
    name: "Inventory check",
    start: 12,
    end: 14,
    places: 2,
    others: 1,
  },
  {
    id: "close",
    name: "Closing crew",
    start: 13,
    end: 17,
    places: 1,
    others: 0,
  },
];

export const initialSchedule = {
  event: "assigned",
  stock: "open",
  close: "open",
};
const holds = (status) =>
  ["assigned", "cancelling", "declined"].includes(status);

export function day(schedule) {
  const booked = shifts.filter((s) => holds(schedule[s.id]));
  const rows = shifts.map((s) => {
    const status = schedule[s.id];
    const conflicts = booked.filter(
      (b) => b.id !== s.id && b.start < s.end && s.start < b.end,
    );
    const reserved = s.others + Number(holds(status));
    return {
      ...s,
      status,
      reserved,
      conflicts,
      available: conflicts.length === 0 && reserved < s.places,
    };
  });
  return {
    rows,
    hours: booked.reduce((n, s) => n + s.end - s.start, 0),
    capacity: {
      shifts: rows.length,
      places: rows.reduce((n, s) => n + s.places, 0),
      reserved: rows.reduce((n, s) => n + s.reserved, 0),
    },
  };
}

// An existing reservation represents one accepted application. The worker
// only sees their own records. Confirmed cancellations retain acceptance.
export function sampleOutcomes(rows, personal) {
  const records = [];
  for (const { id, name, status, others } of rows) {
    if (!personal) {
      for (let i = 0; i < others; i++)
        records.push({
          id: id + "-" + i,
          name,
          existing: true,
          status: "assigned",
        });
    }
    if (status !== "open") records.push({ id, name, existing: false, status });
  }
  const counts = {
    applications: records.length,
    accepted: 0,
    pending: 0,
    rejected: 0,
    withdrawn: 0,
    cancelled: 0,
  };
  for (const record of records) {
    const { status } = record;
    if (holds(status) || status === "cancelled") counts.accepted++;
    if (status === "cancelled") counts.cancelled++;
    if (status === "applied") counts.pending++;
    if (status === "rejected") counts.rejected++;
    if (status === "withdrawn") counts.withdrawn++;
  }
  return { records, counts };
}

export function changeSchedule(schedule, { id, action }) {
  if (action === "reset") return initialSchedule;
  const row = day(schedule).rows.find((s) => s.id === id);
  if (!row) return schedule;
  const next = {
    open: { apply: row.available && "applied" },
    applied: {
      accept: row.available && "assigned",
      reject: "rejected",
      withdraw: "withdrawn",
    },
    assigned: { cancel: "cancelling" },
    cancelling: { confirm: "cancelled", deny: "declined" },
  }[row.status]?.[action];
  return typeof next === "string" ? { ...schedule, [id]: next } : schedule;
}

// Reconciled earlier work. Today's schedule cannot earn money by itself.
export const earnings = [
  {
    currency_code: "INR",
    snapshots: 3,
    total: "4820.50",
    total_count: 2,
    estimated: "1510.00",
    estimated_count: 1,
    projected: null,
    projected_count: 0,
    latest: "2027-01-14T11:30:00Z",
  },
  {
    currency_code: "USD",
    snapshots: 1,
    total: "0.00",
    total_count: 1,
    estimated: null,
    estimated_count: 0,
    projected: "64.00",
    projected_count: 1,
    latest: "2027-01-12T12:00:00Z",
  },
];
