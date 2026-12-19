import { createClient } from '@supabase/supabase-js'

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL
const supabaseKey = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY

// Guardar o contexto original antes que o SDK processe e limpe o
// fragmento. A tela de senha deve verificar a sessão desse link, e
// não reutilizar silenciosamente uma sessão de outro usuário.
const fragmento = new URLSearchParams(window.location.hash.slice(1))
export const fluxoInicialSenha = {
  tipo: fragmento.get('type'),
  token: fragmento.get('access_token')
}

export const supabase = createClient(
  supabaseUrl,
  supabaseKey
)
