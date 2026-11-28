const { z } = require("zod");
const contactsService = require("../services/contacts.service");

const contactSchema = z.object({
  name: z.string().trim().min(2).max(60),
  phone: z
    .string()
    .trim()
    .regex(/^\+?[\d\s\-()]{7,20}$/, "Teléfono no válido")
    .refine((v) => v.replace(/\D/g, "").length >= 7, "Teléfono no válido"),
  relation: z.string().trim().min(2).max(30),
});

// El id puede ser numérico o texto según tu schema; esto cubre ambos casos
const parseId = (raw) => (/^\d+$/.test(raw) ? Number(raw) : raw);
const getUserId = (req) => req.user.id; // ← igual que en report.controller.js

async function list(req, res, next) {
  try {
    res.json({ contacts: await contactsService.listContacts(getUserId(req)) });
  } catch (err) {
    next(err);
  }
}

async function create(req, res, next) {
  try {
    const data = contactSchema.parse(req.body);
    const contacts = await contactsService.addContact(getUserId(req), data);
    res.status(201).json({ contacts });
  } catch (err) {
    next(err);
  }
}

async function update(req, res, next) {
  try {
    const data = contactSchema.parse(req.body);
    const contacts = await contactsService.updateContact(
      getUserId(req),
      parseId(req.params.id),
      data
    );
    res.json({ contacts });
  } catch (err) {
    next(err);
  }
}

async function remove(req, res, next) {
  try {
    const contacts = await contactsService.deleteContact(
      getUserId(req),
      parseId(req.params.id)
    );
    res.json({ contacts });
  } catch (err) {
    next(err);
  }
}

module.exports = { list, create, update, remove };