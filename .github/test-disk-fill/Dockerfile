# The released go-runner with this branch's experiment and helper binaries.
FROM docker.io/litmuschaos/go-runner:3.34.0
USER root
COPY out/experiments out/helpers /litmus/
RUN chown litmus:0 /litmus/experiments /litmus/helpers && chmod 755 /litmus/experiments /litmus/helpers
USER litmus
