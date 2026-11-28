const prisma = require("../lib/prisma");
const AppError = require("../utils/AppError"); // ← copia esta línea igual que en journal.service.js

const MAX_CONTACTS = 5;
const contactSelect = { id: true, name: true, phone: true, relation: true };

async function listContacts(userId) {
  const user = await prisma.user.findUnique({
    where: { id: userId },
    select: { emergencyContacts: { select: contactSelect, orderBy: { id: "asc" } } },
  });
  return user?.emergencyContacts ?? [];
}

async function addContact(userId, data) {
  const user = await prisma.user.findUnique({
    where: { id: userId },
    select: { _count: { select: { emergencyContacts: true } } },
  });
  if ((user?._count.emergencyContacts ?? 0) >= MAX_CONTACTS) {
    throw new AppError(`Puedes tener hasta ${MAX_CONTACTS} contactos de confianza`, 400);
  }
  await prisma.user.update({
    where: { id: userId },
    data: { emergencyContacts: { create: data } },
  });
  return listContacts(userId);
}

async function updateContact(userId, contactId, data) {
  try {
    // El update anidado solo encuentra contactos de ESTE usuario
    await prisma.user.update({
      where: { id: userId },
      data: { emergencyContacts: { update: { where: { id: contactId }, data } } },
    });
  } catch (err) {
    if (err.code === "P2025") throw new AppError("Contacto no encontrado", 404);
    throw err;
  }
  return listContacts(userId);
}

async function deleteContact(userId, contactId) {
  await prisma.$transaction(async (tx) => {
    const user = await tx.user.findUnique({
      where: { id: userId },
      select: { emergencyContacts: { select: { id: true } } },
    });
    const contacts = user?.emergencyContacts ?? [];
    if (!contacts.some((c) => String(c.id) === String(contactId))) {
      throw new AppError("Contacto no encontrado", 404);
    }
    // Regla obligatoria: siempre debe quedar al menos un contacto
    if (contacts.length <= 1) {
      throw new AppError("Debes conservar al menos un contacto de confianza", 400);
    }
    await tx.user.update({
      where: { id: userId },
      data: { emergencyContacts: { delete: { id: contactId } } },
    });
  });
  return listContacts(userId);
}

module.exports = { listContacts, addContact, updateContact, deleteContact };