import type { MetadataRoute } from "next";

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: "Callcut Social Agent",
    short_name: "Callcut",
    description: "Autonomous AI Social Media Studio with Live Agent Cursors & 1-Tap Approval",
    start_url: "/",
    display: "standalone",
    background_color: "#0C0E10",
    theme_color: "#AEDB49",
    icons: [
      {
        src: "/api/media/assets/brand-logo.svg",
        sizes: "any",
        type: "image/svg+xml",
      },
    ],
  };
}
