const journalService = require("../services/journal.service");
const aiService = require("../services/ai.service");

async function week(req, res, next) {
  try {
    const result = await journalService.listEntries(req.userId, { limit: 14 });
    const entries = Array.isArray(result)
      ? result
      : result.entries ?? result.items ?? [];
    res.json(await aiService.weekAnalysis(req.userId, entries));
  } catch (err) {
    next(err);
  }
}

module.exports = { week };