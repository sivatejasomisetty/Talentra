import { useState } from "react";
import "./coverage.css";

const sources = {
  LinkedIn: [
    "https://www.linkedin.com/help/linkedin/answer/a540837/add-sections-to-your-profile",
    "https://www.linkedin.com/help/linkedin/answer/a543852/creating-a-linkedin-page",
  ],
  Monster: [
    "https://www.monster.com/resume/upload",
    "https://hiring.monster.com/help-center/account-management/monster-account-administrative-tools/",
  ],
  Naukri: [
    "https://www.naukri.com/blog/how-to-set-your-naukri-profile/",
    "https://www.naukri.com/recruit/learning-center/guides/job-posting",
  ],
};
export const coverage = [
  [
    "LinkedIn",
    "Candidate",
    "Education",
    "Modelled",
    "profile.candidate_education",
    "institution_name",
    "Qualifications, field of study and grading scale.",
  ],
  [
    "LinkedIn",
    "Candidate",
    "Skills",
    "Modelled",
    "profile.candidate_skill",
    "proficiency_key",
    "Skill reference, experience and primary skill flag.",
  ],
  [
    "LinkedIn",
    "Candidate",
    "Projects",
    "Modelled",
    "profile.candidate_project",
    "project_name",
    "Role, dates and outcome for each project.",
  ],
  [
    "LinkedIn",
    "Employer",
    "Company identity",
    "Modelled",
    "organisation.organisation",
    "website_url",
    "Display name, company type and website.",
  ],
  [
    "LinkedIn",
    "Employer",
    "Industry and headcount",
    "Gap",
    "organisation.organisation",
    "display_name",
    "The organisation record lacks dedicated sector and size fields. Job categories cannot substitute for these.",
  ],
  [
    "Monster",
    "Candidate",
    "Job title and experience",
    "Modelled",
    "profile.candidate_experience",
    "job_title",
    "Each employment entry has an organisation and dates.",
  ],
  [
    "Monster",
    "Candidate",
    "Confidential résumé",
    "Partial",
    "profile.resume_document",
    "version_number",
    "Document versions and profile visibility exist. A redacted résumé still needs a verified delivery workflow.",
  ],
  [
    "Monster",
    "Employer",
    "Branded job listings",
    "Gap",
    "organisation.organisation",
    "display_name",
    "No dedicated company video, description or logo inheritance on listings.",
  ],
  [
    "Naukri",
    "Candidate",
    "Employment history",
    "Modelled",
    "profile.candidate_experience",
    "organisation_name",
    "Current and previous roles share one employment timeline.",
  ],
  [
    "Naukri",
    "Candidate",
    "Education history",
    "Modelled",
    "profile.candidate_education",
    "qualification_key",
    "Education links to a standard qualification and institution.",
  ],
  [
    "Naukri",
    "Employer",
    "Company profile and logo",
    "Partial",
    "organisation.organisation",
    "legal_name",
    "Company identity is available. Organisation-specific logos on job listings remain open.",
  ],
  [
    "Talentra",
    "Candidate",
    "Purpose-limited access",
    "Extension",
    "profile.candidate_access_grant",
    "expires_at",
    "Grant access by purpose and tenant with expiration and revocation.",
  ],
  [
    "Talentra",
    "Employer",
    "Verification records",
    "Extension",
    "organisation.organisation_identifier",
    "identifier_value_token",
    "Store a token and verification status per country and identifier type.",
  ],
  [
    "Talentra",
    "Employer",
    "External gig earnings",
    "Extension",
    "gig.external_fulfilment_reference",
    "external_status",
    "Track projected, estimated and reconciled earnings beside the fulfilment reference.",
  ],
];

export default function Coverage({ inspect }) {
  const [site, setSite] = useState("All"),
    [actor, setActor] = useState("Both"),
    [gaps, filter] = useState(false);
  const visible = coverage.filter(
    ([s, a, stateName, state]) =>
      (site === "All" || site === s) &&
      (actor === "Both" || actor === a) &&
      (!gaps || ["Gap", "Partial"].includes(state)),
  );
  return (
    <details className="coverage">
      <summary>
        Compare profile coverage <span>LinkedIn · Monster · Naukri</span>
      </summary>
      <p className="caption">
        Public profile features compared with our schema snapshot. Modelled
        means a corresponding field exists. Extensions highlight Talentra’s
        design choices. Competitors’ internal schemas and implementation quality
        are unknown.
      </p>
      <div className="tools">
        <select
          aria-label="Platform"
          value={site}
          onChange={(e) => setSite(e.target.value)}
        >
          <option value="All">All platforms</option>
          {[...Object.keys(sources), "Talentra"].map((s) => (
            <option key={s}>{s}</option>
          ))}
        </select>
        <select
          aria-label="Profile type"
          value={actor}
          onChange={(e) => setActor(e.target.value)}
        >
          <option value="Both">Both profiles</option>
          <option>Candidate</option>
          <option>Employer</option>
        </select>
        <button
          className="secondary"
          aria-pressed={gaps}
          onClick={() => filter(!gaps)}
        >
          Gaps only
        </button>
        <small>{visible.length} comparisons</small>
      </div>
      {!visible.length && <p>No comparisons match these filters.</p>}
      {visible.map(([s, a, title, state, table, field, note]) => (
        <article key={s + title}>
          <div>
            <small>
              {s} · {a}
            </small>
            <h3>{title}</h3>
          </div>
          <div>
            <b>{state}</b> · {note}
            {sources[s] && (
              <>
                {" "}
                <a
                  href={sources[s][a === "Employer" ? 1 : 0]}
                  target="_blank"
                  rel="noreferrer"
                >
                  Source ↗
                </a>
              </>
            )}
          </div>
          <button className="secondary" onClick={() => inspect(table)}>
            {state === "Gap" ? "Inspect related table" : "Inspect " + field} →
          </button>
        </article>
      ))}
    </details>
  );
}
