export default async function () {
  return {
    'tool.definition': async ({ toolID }, output) => {
      if (toolID !== 'bash') return;
      const original = 'Only commit, amend, push, or create PRs when explicitly requested.';
      const replacement = "Only commit when explicitly requested or when an approved workflow requires the commit within the authorized scope and the agent's role. Only amend, push, or create PRs when explicitly requested.";
      const first = output.description.indexOf(original);
      if (first === -1) {
        console.warn('[workflow-commit-tool-description] bash source sentence missing; description unchanged');
      } else if (output.description.indexOf(original, first + original.length) !== -1) {
        console.warn('[workflow-commit-tool-description] bash source sentence duplicated; description unchanged');
      } else {
        output.description = output.description.replace(original, replacement);
      }
    },
  };
}
