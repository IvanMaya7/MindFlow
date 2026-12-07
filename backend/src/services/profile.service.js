const prisma = require("../lib/prisma");

async function updateProfile(userId, { displayName }) {
  return prisma.user.update({
    where: { id: userId },
    data: { displayName },
    select: { id: true, email: true, displayName: true },
  });
}

// Borra la cuenta y TODO lo que depende de ella, en una sola transacción:
// si algo falla, no se borra nada a medias.
const deleteAccount = async (userId) => {
  const user = await prisma.user.findUnique({
    where: { id: userId },
    select: { id: true, email: true },
  });
  if (!user) throw new AppError('Usuario no encontrado', 404);

  await prisma.$transaction([
    prisma.aiInsight.deleteMany({ where: { userId } }),
    prisma.journalEntry.deleteMany({ where: { userId } }),
    prisma.emergencyContact.deleteMany({ where: { userId } }),
    prisma.passwordReset.deleteMany({ where: { email: user.email } }),
    prisma.user.delete({ where: { id: userId } }),
  ]);
};

module.exports = { updateProfile, deleteAccount };