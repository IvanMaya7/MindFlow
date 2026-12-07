const { z } = require("zod");
const profileService = require("../services/profile.service");

const profileSchema = z.object({
  displayName: z.string().trim().min(2).max(60),
});

async function update(req, res, next) {
  try {
    const data = profileSchema.parse(req.body);
    const userId = req.userId;
    const user = await profileService.updateProfile(userId, data);
    res.json({ user });
  } catch (err) {
    next(err);
  }
}

const remove = async (req, res, next) => {
  try {
    await profileService.deleteAccount(req.userId);
    res.json({ message: 'Tu cuenta fue eliminada' });
  } catch (err) {
    next(err);
  }
};

module.exports = { update, remove };