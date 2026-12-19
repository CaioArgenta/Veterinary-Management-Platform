const express = require('express');
const router = express.Router();

const auth = require('../middlewares/auth');
const apenasAdministrador = require('../middlewares/apenasAdministrador');
const rastreabilidadeController = require('../controllers/rastreabilidadeController');

router.get('/', auth, apenasAdministrador, rastreabilidadeController.listar);

module.exports = router;