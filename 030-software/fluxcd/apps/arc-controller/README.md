# ARC Controller (`arc-system`)

Installs the GitHub Actions Runner Controller (ARC) controller via the official
`gha-runner-scale-set-controller` Helm chart (OCI).

- Namespace: `arc-system` (restricted Pod Security labels)
- Manages runner scale sets and ephemeral runner lifecycle
- No runner workloads run here; runners live in `arc-runners`

## Notes

- Chart version is pinned; update deliberately.
- Controller uses a non-root, read-only security context and drops all capabilities.
- Cilium policy allows DNS, Kubernetes API, and outbound GitHub/OCI traffic.
