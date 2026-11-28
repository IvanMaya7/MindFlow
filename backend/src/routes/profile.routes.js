const { Router } = require("express");
const authMiddleware = require("../middlewares/auth.middleware");
const ctrl = require("../controllers/profile.controller");

const router = Router();
router.use(authMiddleware);
router.patch("/", ctrl.update);

module.exports = router;