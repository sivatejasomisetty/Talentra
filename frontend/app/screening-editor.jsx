"use client";

import { useState } from "react";
import { Questionnaire } from "./hiring";
import "./screening-editor.css";

const types = {
  text: "Written response",
  boolean: "Yes or no",
  single_choice: "Choose one",
  multiple_choice: "Choose several",
};
const choices = (q) => q.type.endsWith("_choice");
const options = (q) =>
  choices(q)
    ? q.lines
        .split("\n")
        .map((s) => s.trim())
        .filter(Boolean)
    : [];
const repeated = (list) =>
  new Set(list.map((s) => s.toLowerCase())).size !== list.length;

export function buildQuestions(draft) {
  const result = draft.map((q, index) => {
    const prompt = q.prompt.trim(),
      labels = options(q);
    const prefix = "Question " + (index + 1) + " ";
    if (!prompt) throw Error(prefix + "needs a prompt.");
    if (choices(q) && (labels.length < 2 || labels.length > 20))
      throw Error(prefix + "needs 2 to 20 options, one per line.");
    if (repeated(labels))
      throw Error(prefix + "has duplicate options. Use distinct labels.");
    if (labels.some((s) => s.length > 500))
      throw Error(prefix + "has an option longer than 500 characters.");
    return { type: q.type, prompt, required: q.required, options: labels };
  });
  if (repeated(result.map((q) => q.prompt)))
    throw Error("Each question needs a different prompt.");
  return result;
}

export function ScreeningEditor({ draft, update, busy }) {
  const [preview, toggle] = useState(false);
  function change(i, patch) {
    update(draft.map((q, index) => (i === index ? { ...q, ...patch } : q)));
  }
  function move(i, step) {
    const list = [...draft];
    [list[i], list[i + step]] = [list[i + step], list[i]];
    update(list);
  }
  const sample = {
    title: "Screening questions",
    questions: draft.map((q, i) => ({
      ...q,
      prompt: q.prompt.trim() || "Question " + (i + 1),
      options: options(q).map((label, id) => ({ id, label })),
    })),
  };
  return (
    <fieldset className="authoring" disabled={busy}>
      <legend>
        Screening <em>questions.</em>
      </legend>
      <p>
        Ask about skills and availability. Leave out personal identifiers.
        Questions are fixed once the job is published.
      </p>
      {draft.length > 0 && (
        <div className="tools">
          <span className="kicker">
            {draft.length} of 20 · {draft.filter((q) => q.required).length}{" "}
            required
          </span>
          <button
            type="button"
            className="secondary"
            aria-pressed={preview}
            onClick={() => toggle(!preview)}
          >
            {preview ? "Edit questions" : "Preview as candidate"}
          </button>
        </div>
      )}
      {preview ? (
        <fieldset className="previewForm" disabled>
          <Questionnaire form={sample} />
        </fieldset>
      ) : (
        draft.map((q, i) => (
          <section
            key={q.id}
            className="questionEditor"
            aria-label={"Screening question " + (i + 1)}
          >
            <div className="questionHeading">
              <span className="kicker">
                Question {String(i + 1).padStart(2, "0")}
              </span>
              <div>
                <button
                  type="button"
                  aria-label={"Move question " + (i + 1) + " up"}
                  disabled={i === 0}
                  onClick={() => move(i, -1)}
                >
                  ↑
                </button>
                <button
                  type="button"
                  aria-label={"Move question " + (i + 1) + " down"}
                  disabled={i === draft.length - 1}
                  onClick={() => move(i, 1)}
                >
                  ↓
                </button>
                <button
                  type="button"
                  aria-label={"Remove question " + (i + 1)}
                  onClick={() => update(draft.filter((x) => x.id !== q.id))}
                >
                  Remove
                </button>
              </div>
            </div>
            <label>
              Question prompt
              <input
                required
                maxLength={500}
                value={q.prompt}
                onChange={(e) => change(i, { prompt: e.target.value })}
                placeholder="Which tools have you used on a project?"
              />
            </label>
            <div className="questionSettings">
              <label>
                Answer format
                <select
                  value={q.type}
                  onChange={(e) => change(i, { type: e.target.value })}
                >
                  {Object.entries(types).map(([k, label]) => (
                    <option value={k} key={k}>
                      {label}
                    </option>
                  ))}
                </select>
              </label>
              <label>
                <input
                  type="checkbox"
                  checked={q.required}
                  onChange={(e) => change(i, { required: e.target.checked })}
                />{" "}
                Required
              </label>
            </div>
            {choices(q) && (
              <label>
                Answer options · one per line
                <textarea
                  required
                  value={q.lines}
                  maxLength={10020}
                  placeholder={"PostgreSQL\nPython\nSpreadsheets"}
                  onChange={(e) => change(i, { lines: e.target.value })}
                />
              </label>
            )}
          </section>
        ))
      )}
      {!preview && draft.length < 20 && (
        <button
          type="button"
          className="secondary"
          onClick={() =>
            update([
              ...draft,
              {
                id: crypto.randomUUID(),
                prompt: "",
                type: "text",
                lines: "",
                required: true,
              },
            ])
          }
        >
          Add screening question
        </button>
      )}
    </fieldset>
  );
}
