FROM nginx:alpine

COPY app/public /var/www/html/public

COPY docker/nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80
