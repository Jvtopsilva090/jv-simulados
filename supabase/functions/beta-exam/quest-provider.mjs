/**
 * Reserved integration boundary. No network calls or credentials are used in this beta.
 * Enabling a real provider requires written approval and server-side implementation.
 */
export function createQuestProvider() {
  return {
    async fetchQuestions() {
      throw new Error('commercial_license_not_configured');
    }
  };
}
