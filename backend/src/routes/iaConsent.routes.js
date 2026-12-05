const { Router } = require('express');
const auth = require('../middlewares/auth.middleware'); // <- copia este require igual que en contacts.routes.js
const prisma = require('../lib/prisma');     // <- copia este require igual que en contacts.service.js

const router = Router();
router.use(auth);

// ¿Tiene activada la IA?
router.get('/', async (req, res, next) => {
  try {
    const u = await prisma.user.findUnique({
      where: { id: req.userId },
      select: { allowAiAnalysis: true },
    });
    res.json({ allowAiAnalysis: u?.allowAiAnalysis === true });
  } catch (e) {
    next(e);
  }
});

// Activar o desactivar
router.put('/', async (req, res, next) => {
  try {
    const value = req.body?.allowAiAnalysis;
    if (typeof value !== 'boolean') {
      return res.status(400).json({ message: 'Valor no válido' });
    }
    await prisma.user.update({
      where: { id: req.userId },
      data: { allowAiAnalysis: value },
    });
    res.json({ allowAiAnalysis: value });
  } catch (e) {
    next(e);
  }
});

module.exports = router;