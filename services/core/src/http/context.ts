export interface RequestContextVariables {
  correlationId: string;
  correlationValid: boolean;
}

export type AppEnv = {
  Variables: RequestContextVariables;
};
