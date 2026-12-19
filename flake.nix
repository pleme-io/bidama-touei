{
  description = "bidama-touei, a blue distribution - the one-model law packaged: every access surface a projection of the declared structure";

  inputs.blue.url = "github:pleme-io/blue";

  outputs = { blue, ... }: blue.lib.project { src = ./.; };
}
