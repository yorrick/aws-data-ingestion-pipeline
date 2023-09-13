ARG PYTHON_VERSION
FROM public.ecr.aws/lambda/python:$PYTHON_VERSION

ENV PATH "/root/.local/bin:$PATH"

WORKDIR /app

# install stuff
RUN set -eux; \
    yum install -y git curl zip unzip which


# install poetry
RUN curl -sSL https://install.python-poetry.org | python3 - --version 1.5.1


# install aws cli
RUN curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip" \
    && unzip awscliv2.zip \
    && ./aws/install

ENV SHELL "bash"

# bypass the normal event handler entrypoint:
ENTRYPOINT ["/bin/bash", "-c"]
