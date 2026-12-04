const prisma = require("../lib/prisma");
const AppError = require("../utils/AppError"); // ← igual que en tus otros archivos (ver paso 3)

const DAILY_LIMIT = 5;
const COOLDOWN_MIN = 30;

// Inicio del día del usuario (medianoche en SU zona horaria), expresado en UTC.
// offsetMin es el desfase de la app: México (UTC-6) manda -360.
function startOfUserDay(offsetMin) {
  const local = new Date(Date.now() + offsetMin * 60000);
  const localMidnightAsUtc = Date.UTC(
    local.getUTCFullYear(),
    local.getUTCMonth(),
    local.getUTCDate()
  );
  return new Date(localMidnightAsUtc - offsetMin * 60000);
}

const createEntry = async (userId, data, { tzOffset = 0 } = {}) => {
  const start = startOfUserDay(tzOffset);
  const today = { userId, createdAt: { gte: start } };

  // Tope de registros por día
  const count = await prisma.journalEntry.count({ where: today });
  if (count >= DAILY_LIMIT) {
    throw new AppError(
      `Llegaste al límite de ${DAILY_LIMIT} registros por hoy. Mañana puedes continuar.`,
      429
    );
  }

  // Espera mínima entre registros (dentro del mismo día del usuario)
  const last = await prisma.journalEntry.findFirst({
    where: today,
    orderBy: { createdAt: "desc" },
    select: { createdAt: true },
  });
  if (last) {
    const waitMs = last.createdAt.getTime() + COOLDOWN_MIN * 60 * 1000 - Date.now();
    if (waitMs > 0) {
      const mins = Math.ceil(waitMs / 60000);
      throw new AppError(`Espera ${mins} min para tu siguiente registro`, 429);
    }
  }

  return prisma.journalEntry.create({ data: { userId, ...data } });
};

const listEntries = async (userId, { limit, offset }) => {
  const [entries, total] = await Promise.all([
    prisma.journalEntry.findMany({
      where: { userId },
      orderBy: { entryDate: "desc" },
      take: limit,
      skip: offset,
    }),
    prisma.journalEntry.count({ where: { userId } }),
  ]);
  return { entries, total };
};

module.exports = { createEntry, listEntries };