const api = process.env.TALENTRA_API_ORIGIN;
export default {
  experimental: { cpus: 1 },
  async rewrites() {
    return {
      beforeFiles: api
        ? [
            "/auth/browser",
            "/api/v1/me",
            "/api/v1/me/workspaces",
            "/api/v1/tenants",
            "/api/v1/billing",
            "/api/v1/platform/checks",
            "/api/v1/gigs/:path*",
            "/api/v1/consulting/:path*",
            "/api/v1/employer/:path*",
            "/api/v1/campus/:path*",
            "/api/v1/candidates/me",
            "/api/v1/candidates/me/phone",
            "/api/v1/applications/:path*",
            "/api/v1/jobs/:path*",
            "/api/v1/recruiter/jobs/:path*",
            "/api/v1/analytics/overview",
            "/api/v1/analytics/progression",
          ].map((source) => ({
            source,
            destination: new URL(api).origin + source,
          }))
        : [],
    };
  },
};
