DROP DATABASE IF EXISTS mini_social_network;
CREATE DATABASE mini_social_network;
USE mini_social_network;

-- bảng users
CREATE TABLE users (
    user_id INT PRIMARY KEY AUTO_INCREMENT,
    username VARCHAR(50) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- bảng posts
CREATE TABLE posts (
    post_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT,
    content TEXT NOT NULL,
    like_count INT DEFAULT 0,
    comment_count INT DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (user_id)
    REFERENCES users(user_id)
);

-- fulltext search
CREATE FULLTEXT INDEX idx_posts_content
ON posts(content);

-- bảng comments
CREATE TABLE comments (
    comment_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT,
    user_id INT,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (post_id)
    REFERENCES posts(post_id),

    FOREIGN KEY (user_id)
    REFERENCES users(user_id)
);

-- bảng likes
CREATE TABLE likes (
    like_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT,
    post_id INT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    UNIQUE(user_id, post_id),

    FOREIGN KEY (user_id)
    REFERENCES users(user_id),

    FOREIGN KEY (post_id)
    REFERENCES posts(post_id)
);

-- bảng friends
CREATE TABLE friends (
    friendship_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT,
    friend_id INT,
    status VARCHAR(20) DEFAULT 'pending',
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (user_id)
    REFERENCES users(user_id),

    FOREIGN KEY (friend_id)
    REFERENCES users(user_id)
);

-- bảng log
CREATE TABLE post_logs (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT,
    post_content TEXT,
    deleted_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- users
INSERT INTO users(username, password, email)
VALUES
('alice', '123456', 'alice@gmail.com'),
('bob', '123456', 'bob@gmail.com'),
('charlie', '123456', 'charlie@gmail.com');

-- posts
INSERT INTO posts(user_id, content)
VALUES
(1, 'Hello from Alice'),
(2, 'Learning MySQL Trigger'),
(3, 'Database project is interesting');

-- likes
INSERT INTO likes(user_id, post_id)
VALUES
(2, 1),
(3, 1),
(1, 2);

-- comments
INSERT INTO comments(post_id, user_id, content)
VALUES
(1, 2, 'Nice post'),
(1, 3, 'Very good'),
(2, 1, 'Keep learning');

-- friends
INSERT INTO friends(user_id, friend_id, status)
VALUES
(1, 2, 'accepted'),
(1, 3, 'pending');

-- Chức năng 1: Khung nhìn Hồ sơ
CREATE VIEW view_user_info AS 
SELECT user_id, username, email, created_at FROM users;

SELECT * FROM view_user_info;
-- Chức năng 2: Đăng ký tài khoản 

DELIMITER // 
CREATE PROCEDURE sp_add_user(
	IN p_username VARCHAR(50),
    IN p_password VARCHAR(255),
    IN p_email VARCHAR(100)
)
BEGIN 
		-- kiểm tra username
    IF EXISTS
		(
			SELECT 1 FROM users 
			WHERE username = p_username
		) THEN 
    
		SIGNAL SQLSTATE '45000'
		SET MESSAGE_TEXT = 'Lỗi: username đã tồn tại';
        
		-- kiểm tra email
    ELSEIF EXISTS 
		(
			SELECT 1
			FROM users
			WHERE email = p_email
		) THEN
    
		SIGNAL SQLSTATE '45000'
		SET MESSAGE_TEXT = 'Lỗi: email đã tồn tại';
    ELSE
		-- Thêm user mới
		INSERT INTO users(username, password, email)
        VALUES(p_username, p_password, p_email);
	END IF;
END //

DELIMITER ;

CALL sp_add_user ('Anh Độ MIXI', 19052007, 'domixi@gmail.com');	

-- Chức năng 3: Tự động đếm tương tác

-- Trigger LIKE INSERT
DELIMITER //
CREATE TRIGGER tg_after_like_insert 
AFTER INSERT ON likes 
FOR EACH ROW 
BEGIN 
	UPDATE posts 
    SET like_count = like_count + 1
    WHERE post_id = NEW.post_id;
END //
DELIMITER ;

SELECT * FROM posts;

INSERT INTO likes(user_id, post_id)
VALUES (1,1);

-- Trigger LIKE DELETE
DELIMITER //

CREATE TRIGGER tg_after_like_delete
AFTER DELETE ON likes
FOR EACH ROW
BEGIN

    UPDATE posts 
    SET like_count = GREATEST(like_count - 1, 0)
    WHERE post_id = NEW.post_id;

END //
DELIMITER ;	

--  Trigger COMMENT INSERT
DELIMITER //

CREATE TRIGGER tg_after_comment_insert
AFTER INSERT ON comments
FOR EACH ROW
BEGIN
    -- Sau khi thêm comment mới
    -- tự động cộng thêm 1 comment_count

    UPDATE posts
    SET comment_count = comment_count + 1
    WHERE post_id = NEW.post_id;

END //

DELIMITER ;

-- TRIGGER COMMENT DELETE

DELIMITER //

CREATE TRIGGER tg_after_comment_delete
AFTER DELETE ON comments
FOR EACH ROW
BEGIN

    UPDATE posts
    SET comment_count = GREATEST(comment_count - 1, 0)
    WHERE post_id = OLD.post_id;

END //

DELIMITER ;

-- chức năng 4: 

DELIMITER //

CREATE PROCEDURE sp_user_activity_report()
BEGIN
    SELECT 
        u.user_id,
        u.username,

        -- Tổng số bài viết
        COUNT(DISTINCT p.post_id) AS total_posts,

        -- Tổng số lượt like user đã thực hiện
        COUNT(DISTINCT l.like_id) AS total_likes,

        -- Tổng số comment user đã thực hiện
        COUNT(DISTINCT c.comment_id) AS total_comments

    FROM users u
    LEFT JOIN posts p ON u.user_id = p.user_id
    LEFT JOIN likes l ON u.user_id = l.user_id
    LEFT JOIN comments c ON u.user_id = c.user_id

    GROUP BY u.user_id, u.username
    ORDER BY u.user_id;
END //

DELIMITER ;

-- Chức năng 5: 
DELIMITER //

CREATE PROCEDURE sp_delete_user (
    IN p_user_id INT
)
BEGIN
    DECLARE exit HANDLER FOR SQLEXCEPTION
    BEGIN
        -- Nếu có bất kỳ lỗi nào, rollback toàn bộ
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Lỗi: Xóa tài khoản thất bại, đã ROLLBACK.';
    END;

    START TRANSACTION;

    -- Xóa likes của user (user là người like)
    DELETE FROM likes
    WHERE user_id = p_user_id;

    -- Xóa likes trên các bài viết của user (người khác like bài của user)
    DELETE l
    FROM likes l
    JOIN posts p ON l.post_id = p.post_id
    WHERE p.user_id = p_user_id;

    -- Xóa comments của user
    DELETE FROM comments
    WHERE user_id = p_user_id;

    -- Xóa comments trên các bài viết của user
    DELETE c
    FROM comments c
    JOIN posts p ON c.post_id = p.post_id
    WHERE p.user_id = p_user_id;

    -- Xóa quan hệ bạn bè (user là người gửi)
    DELETE FROM friends
    WHERE user_id = p_user_id;

    -- Xóa quan hệ bạn bè (user là người nhận)
    DELETE FROM friends
    WHERE friend_id = p_user_id;

    -- Xóa logs các bài viết của user (nếu muốn toàn vẹn luôn)
    DELETE pl
    FROM post_logs pl
    JOIN posts p ON pl.post_id = p.post_id
    WHERE p.user_id = p_user_id;

    -- Xóa các bài viết của user
    DELETE FROM posts
    WHERE user_id = p_user_id;

    -- Cuối cùng xóa user
    DELETE FROM users
    WHERE user_id = p_user_id;

    COMMIT;
END //

DELIMITER ;

-- Chức năng 6:

DELIMITER //

CREATE TRIGGER tg_before_friend_insert
BEFORE INSERT ON friends
FOR EACH ROW
BEGIN
    -- 1. Tự kết bạn với chính mình
    IF NEW.user_id = NEW.friend_id THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Lỗi: Không thể kết bạn với chính mình.';
    END IF;

    -- 2. Trùng lặp dữ liệu (cùng chiều)
    IF EXISTS (
        SELECT 1
        FROM friends
        WHERE user_id = NEW.user_id
          AND friend_id = NEW.friend_id
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Lỗi: Quan hệ bạn bè đã tồn tại.';
    END IF;

    -- 3. Lời mời đảo chiều (B gửi A trong khi A đã gửi B)
    IF EXISTS (
        SELECT 1
        FROM friends
        WHERE user_id = NEW.friend_id
          AND friend_id = NEW.user_id
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Lỗi: Đã tồn tại lời mời kết bạn đảo chiều.';
    END IF;
END //

DELIMITER ;


