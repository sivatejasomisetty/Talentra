const api = process.env.TALENTRA_API_ORIGIN;
export default {
  experimental: { cpus: 1 },
  async rewrites() {
    return {
      beforeFiles: api
        ? ["/auth/browser", "/api/v1/me", "/api/v1/analytics/overview"].map(
            (source) => ({
              source,
              destination: new URL(api).origin + source,
            }),
          )
        : [],
    };
  },
};
