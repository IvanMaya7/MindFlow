const { Router } = require("express");
const authMiddleware = require("../middlewares/auth.middleware");
const ctrl = require("../controllers/analysis.controller");

const router = Router();
router.use(authMiddleware);
router.get("/week", ctrl.week);

module.exports = router;