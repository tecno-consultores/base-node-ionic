variable "IMAGE_NAME" {
  default = "sinfallas/base-node-ionic"
}

variable "BUILD_DATE" {
  default = ""
}

variable "CACHE_BUST" {
  default = ""
}

variable "HOST_PLATFORM" {
  default = "linux/amd64"
}

variable "PLATFORMS" {
  default = "linux/arm64,linux/amd64"
}

variable "NODE_VERSIONS" {
  default = "22,24,26"
}

variable "LATEST_NODE_VERSION" {
  default = "26"
}

variable "PNPM_VERSION" {
  default = "latest"
}

variable "IONIC_VERSION" {
  default = "latest"
}

group "default" {
  targets = ["validate"]
}

target "_common" {
  context    = "."
  dockerfile = "Dockerfile"
  pull       = true
  args = {
    BUILD_DATE    = BUILD_DATE
    CACHE_BUST    = CACHE_BUST
    PNPM_VERSION  = PNPM_VERSION
    IONIC_VERSION = IONIC_VERSION
  }
}

target "validate" {
  inherits = ["_common"]
  name     = "validate-${node}"
  matrix = {
    node = split(",", NODE_VERSIONS)
  }
  args = {
    NODE_VERSION = node
  }
  platforms = [HOST_PLATFORM]
  tags      = ["${IMAGE_NAME}:validate-${node}"]
  output    = ["type=docker,compression=uncompressed"]
}

target "validate-arm64" {
  inherits  = ["_common"]
  platforms = ["linux/arm64"]
  args = {
    NODE_VERSION = LATEST_NODE_VERSION
  }
  tags   = ["${IMAGE_NAME}:validate-arm64-${LATEST_NODE_VERSION}"]
  output = ["type=docker,compression=uncompressed"]
}

target "release" {
  inherits = ["_common"]
  name     = "node-${node}"
  matrix = {
    node = split(",", NODE_VERSIONS)
  }
  args = {
    NODE_VERSION = node
  }
  platforms = split(",", PLATFORMS)
  tags = node == LATEST_NODE_VERSION ? [
    "${IMAGE_NAME}:${node}",
    "${IMAGE_NAME}:latest",
  ] : [
    "${IMAGE_NAME}:${node}",
  ]
}
