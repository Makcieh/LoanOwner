export interface AppVariables {
  userId: string;
  userEmail: string;
}

export interface AppEnv {
  Bindings: Env;
  Variables: AppVariables;
}
