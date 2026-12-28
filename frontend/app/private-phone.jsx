"use client";
import { useState } from "react";

export function PrivatePhone({ data, saving, submit }) {
  const [country, choose] = useState(data.phone?.country ?? "");
  const [notice, warn] = useState("");
  const { phone, countries } = data;
  if (!data.available)
    return (
      <p>Private phone editing is unavailable on this workspace version.</p>
    );
  if (
    !Array.isArray(countries) ||
    !countries.length ||
    (phone &&
      (!/^[0-9]{4}$/.test(phone.ending) ||
        !phone.contact_id ||
        !Number.isSafeInteger(phone.row_version)))
  )
    return (
      <p role="alert">
        Unable to check your contact. Refresh before making changes.
      </p>
    );
  const previous = phone
    ? { contact_id: phone.contact_id, row_version: phone.row_version }
    : {};
  function edit(e) {
    e.preventDefault();
    const input = e.currentTarget.elements.number;
    const number = input.value.trim();
    if (
      !/^[+][1-9][0-9]{7,14}$/.test(number) ||
      (country === "IN" && !number.startsWith("+91"))
    ) {
      warn(
        country === "IN"
          ? "Use +91 followed by the number, with no spaces."
          : "Include the international prefix and use digits only after the plus sign.",
      );
      input.focus();
      return;
    }
    if (
      phone &&
      !window.confirm(
        "Replace your primary contact and make it private? Changes to the number or country reset verification.",
      )
    )
      return;
    input.value = "";
    warn("");
    submit(
      { action: "save", ...previous, country, number },
      "Private phone saved.",
    );
  }
  return (
    <section className="phoneEditor" aria-label="Private phone">
      <div>
        <div className="kicker">Personal contact</div>
        <h3>{phone ? "Ending in " + phone.ending : "Add a phone number"}</h3>
        {phone && (
          <p>
            {phone.private ? "Private" : "Shared by permission"} ·{" "}
            {phone.verified ? "Verified" : "Unverified"}
          </p>
        )}
        <p>
          Only you can see a number saved here. It won’t change your login or
          appear on job applications.
        </p>
        {phone && (
          <button
            type="button"
            disabled={saving}
            className="secondary"
            onClick={() => {
              if (
                window.confirm(
                  "Remove your primary phone from the candidate profile? Your login will stay the same.",
                )
              )
                submit({ action: "remove", ...previous }, "Contact removed.");
            }}
          >
            Remove phone
          </button>
        )}
      </div>
      <form onSubmit={edit} autoComplete="off">
        <label>
          Number country
          <select
            required
            value={country}
            disabled={saving}
            onChange={(e) => {
              choose(e.target.value);
              warn("");
            }}
          >
            <option value="">Choose country</option>
            {countries.map((c) => (
              <option key={c.code} value={c.code}>
                {c.name}
              </option>
            ))}
          </select>
        </label>
        <label>
          International phone
          <input
            type="tel"
            inputMode="tel"
            name="number"
            required
            autoComplete="off"
            disabled={saving}
            aria-describedby="phoneHint"
            onChange={() => warn("")}
          />
        </label>
        <p id="phoneHint">
          {country === "IN"
            ? "Start with +91."
            : "Start with + and the calling code."}{" "}
          Enter 8–15 digits in total, without spaces.
        </p>
        {notice && <p role="alert">{notice}</p>}
        <button className="secondary" disabled={saving}>
          {phone ? "Replace phone" : "Save private phone"}
        </button>
      </form>
    </section>
  );
}
