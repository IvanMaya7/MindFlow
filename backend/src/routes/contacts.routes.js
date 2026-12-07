const { Router } = require("express");
const authMiddleware = require("../middlewares/auth.middleware");
const ctrl = require("../controllers/contact.controller");

const router = Router();
router.use(authMiddleware);
router.get("/", ctrl.list);
router.post("/", ctrl.create);
router.patch("/:id", ctrl.update);
router.delete("/:id", ctrl.remove);

module.exports = router;