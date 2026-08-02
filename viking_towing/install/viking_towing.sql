-- For ESX / QB / QBox (Add to your owned_vehicles or player_vehicles table)
ALTER TABLE `player_vehicles` 
ADD COLUMN `repossessed` TINYINT(1) DEFAULT 0;

-- Optional: Add a 'repo_fee' column if you want dynamic pricing per car
ALTER TABLE `player_vehicles` 
ADD COLUMN `repo_fee` INT(11) DEFAULT 2500;