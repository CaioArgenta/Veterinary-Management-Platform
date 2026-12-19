const express = require('express')

const auth = require('../middlewares/auth')
const verificarPermissao = require('../middlewares/permissao')
const apenasAdministrador = require('../middlewares/apenasAdministrador')
const funcionariosController = require('../controllers/funcionariosController')

const router = express.Router()

router.use(auth)

router.get(
  '/',
  verificarPermissao('funcionarios', 'visualizar'),
  funcionariosController.listar
)

router.post(
  '/',
  apenasAdministrador,
  funcionariosController.criar
)

router.post(
  '/:id/convite',
  apenasAdministrador,
  funcionariosController.reenviarConvite
)

router.put(
  '/:id',
  apenasAdministrador,
  funcionariosController.atualizar
)

router.patch(
  '/:id/status',
  apenasAdministrador,
  funcionariosController.alterarStatus
)

module.exports = router