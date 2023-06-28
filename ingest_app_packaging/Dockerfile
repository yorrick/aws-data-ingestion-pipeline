ARG PYTHON_VERSION
#FROM python:$PYTHON_VERSION-slim-bullseye
FROM public.ecr.aws/lambda/python:$PYTHON_VERSION


ENV PATH "/root/.local/bin:$PATH"

RUN set -eux; \
    yum install -y git curl zip unzip which

RUN curl -sSL https://install.python-poetry.org | python3 -

RUN \
    curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip" \
    && unzip awscliv2.zip \
    && ./aws/install

ENTRYPOINT ["/bin/bash", "-c"]
