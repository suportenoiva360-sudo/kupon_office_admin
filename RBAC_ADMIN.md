# RBAC no painel admin (resumo)

Este painel aplica permissões vindas do servidor (`admin_my_access()`).
A documentação completa, matriz de papéis, catálogo de permissões e testes
estão em `../kupon_office/RBAC_ADMIN.md`.

Pontos-chave:

- `lib/core/auth/admin_access.dart` carrega papel e permissões.
- `lib/core/routes/app_router.dart` bloqueia rotas sem permissão.
- `admin_shell.dart` esconde itens de menu e SOS sem permissão.
- `admin_employees_page.dart` edita o papel (`admin_role`) em **Funcionários**.
- A segurança real está no Supabase (RLS, RPCs, Storage e Edge Function
  `admin-manage-staff-auth`); o UI apenas evita expor ecrãs/ações.

## Província

- Funcionários com `province_id` definido ficam limitados no servidor a essa
  província (`admin_my_access()` devolve `province_id`/`province_name`).
- `AdminProvinceFilter` (widget reutilizável) adiciona o filtro visual nas
  listas; nas páginas de funcionários o campo **Província de afectação** define
  o limite (vazio = todas).
- Em **Funcionários**, só aparece a opção `super_admin` para sessões
  `super_admin`.
