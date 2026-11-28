const prisma = require("../lib/prisma");

async function updateProfile(userId, { displayName }) {
  return prisma.user.update({
    where: { id: userId },
    data: { displayName },
    select: { id: true, email: true, displayName: true },
  });
}

module.exports = { updateProfile };